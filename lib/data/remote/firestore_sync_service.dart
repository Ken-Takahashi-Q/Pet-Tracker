import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/drift.dart' show Value;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_provider.dart';
import '../../core/widgets/event_photo_encoder.dart';
import '../../core/widgets/pet_photo_image.dart';
import '../../core/widgets/photo_crop_ref.dart';
import '../../core/widgets/photo_viewer.dart';
import '../../domain/activity_subcategory.dart';
import '../local/app_database.dart';
import '../local/database_providers.dart';
import '../local/local_media_cache.dart';
import '../local/tables.dart';
import 'media_store.dart';
import 'pull_cursor.dart';
import 'sync_status.dart';

/// Abstraction over remote sync storage so sync behavior can be unit-tested
/// with an in-memory fake without live Firebase.
abstract class RemoteSyncAdapter {
  Future<UserSyncSnapshot?> pullUserSnapshot(String userId);
  Future<void> pushUserSnapshot(String userId, UserSyncSnapshot snapshot);
}

/// A pulled document whose photos have been resolved to local data URLs.
class _Doc {
  _Doc(this.id, this.reference, this._data);
  final String id;
  final DocumentReference<Map<String, dynamic>> reference;
  final Map<String, dynamic> _data;
  Map<String, dynamic> data() => _data;
}

/// Cloud Firestore implementation storing per-user subcollections under
/// `users/{userId}/{households,pets,events,reminders}`.
class CloudFirestoreSyncAdapter implements RemoteSyncAdapter {
  CloudFirestoreSyncAdapter({this._firestore});

  final FirebaseFirestore? _firestore;

  static const int _maxInlineMediaChars = 700000;
  static const int _batchLimit = 450;

  /// Per-document digest cache keyed by Firestore document path to avoid
  /// redundantly overwriting unchanged remote documents during sync pushes.
  final Map<String, String> _lastSyncedDocDigest = <String, String>{};
  final Map<String, int> _lastCheckedUpdatedAtMicros = <String, int>{};
  final Map<String, DateTime> _userPushWatermarks = <String, DateTime>{};
  final Map<String, DateTime> _sharedPushWatermarks = <String, DateTime>{};

  static const String _digestKey = 'sync.digests';
  final MediaStore _media = MediaStore();
  final Expando<List<PullCursor>> _cursors = Expando<List<PullCursor>>();
  bool _digestsLoaded = false;
  bool _digestsDirty = false;

  /// Photo refs already stored on this device; set by the coordinator.
  Future<Iterable<String?>> Function()? localMediaRefs;

  DateTime? pushWatermarkForUser(String userId) {
    final at = _userPushWatermarks[userId];
    return at?.subtract(const Duration(seconds: 5));
  }

  DateTime? pushWatermarkForShared(String ownerUserId, String householdId) {
    final at = _sharedPushWatermarks['$ownerUserId|$householdId'];
    return at?.subtract(const Duration(seconds: 5));
  }

  // Digests must survive restarts: an incremental pull no longer re-reads
  // every document, so without them the first push would rewrite everything.
  Future<void> _loadDigests() async {
    if (_digestsLoaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_digestKey);
    if (raw != null) {
      _lastSyncedDocDigest.addAll(Map<String, String>.from(jsonDecode(raw) as Map));
    }
    _digestsLoaded = true;
  }

  Future<void> _saveDigests() async {
    if (!_digestsDirty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_digestKey, jsonEncode(_lastSyncedDocDigest));
    _digestsDirty = false;
  }

  static String _scope(String ownerId, [String householdId = '']) =>
      '${FirebaseAuth.instance.currentUser?.uid}|$ownerId|$householdId';

  Future<void> resetCursor(String ownerId, [String householdId = '']) async {
    if (Firebase.apps.isEmpty) return;
    if (householdId.isEmpty) {
      _userPushWatermarks.remove(ownerId);
    } else {
      _sharedPushWatermarks.remove('$ownerId|$householdId');
    }
    await PullCursor.clear(_scope(ownerId, householdId));
  }

  Future<void> resetAllCursors() {
    _userPushWatermarks.clear();
    _sharedPushWatermarks.clear();
    _lastCheckedUpdatedAtMicros.clear();
    return PullCursor.clearAll();
  }

  /// Advances cursors once [snapshot] has been saved to the local database.
  Future<void> commitPull(UserSyncSnapshot snapshot) async {
    final cursors = _cursors[snapshot];
    if (cursors == null) return;
    for (final cursor in cursors) {
      await cursor.commit();
    }
    await _saveDigests();
  }

  Future<List<List<_Doc>>> _localize(
    List<QuerySnapshot<Map<String, dynamic>>> snaps,
  ) async {
    Map<String, String>? onDevice;
    final result = <List<_Doc>>[];
    for (final snap in snaps) {
      final docs = <_Doc>[];
      for (final doc in snap.docs) {
        final data = Map<String, dynamic>.of(doc.data());
        for (final field in const ['photoRef', 'mediaRef']) {
          final raw = data[field];
          if (raw is! String || !raw.contains(MediaStore.scheme)) continue;
          onDevice ??= MediaStore.index(await localMediaRefs?.call() ?? const []);
          data[field] = await _media.toLocal(raw, onDevice);
        }
        docs.add(_Doc(doc.id, doc.reference, data));
      }
      result.add(docs);
    }
    return result;
  }

  /// Uploads photos and swaps in their references. Documents whose upload
  /// failed are dropped from [writes] so the rest still sync; returns the error.
  Future<Object?> _uploadMedia(
    List<
      ({
        DocumentReference<Map<String, dynamic>> ref,
        Map<String, dynamic> data,
        bool merge,
        String digest,
        int updatedAtMicros,
      })
    >
    writes,
  ) async {
    Object? error;
    final failed = <String>{};
    for (final w in writes) {
      w.data['syncedAt'] = FieldValue.serverTimestamp();
      try {
        for (final field in const ['photoRef', 'mediaRef']) {
          final raw = w.data[field];
          if (raw is! String) continue;
          w.data[field] = await _media.toRemote(
            raw,
            w.ref.parent.parent!.id,
            w.data['householdId'] as String,
          );
        }
      } catch (e) {
        debugPrint('Photo upload failed for ${w.ref.path}: $e');
        error = e;
        failed.add(w.ref.path);
      }
    }
    writes.removeWhere((w) => failed.contains(w.ref.path));
    return error;
  }

  static dynamic _digestValue(dynamic value) {
    if (value is String) return MediaStore.canonical(value);
    if (value is Timestamp) {
      return value.millisecondsSinceEpoch ~/ 1000;
    }
    if (value is DateTime) {
      return value.millisecondsSinceEpoch ~/ 1000;
    }
    if (value is Map) {
      final sortedKeys = value.keys.map((k) => k.toString()).toList()..sort();
      return <String, dynamic>{
        for (final k in sortedKeys) k: _digestValue(value[k]),
      };
    }
    if (value is List) {
      return <dynamic>[for (final item in value) _digestValue(item)];
    }
    return value;
  }

  static String _digestMap(Map<String, dynamic> data) =>
      sha1.convert(utf8.encode(jsonEncode(_digestValue(data)))).toString();

  void _recordPulledDigest(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> normalizedMap, {
    int? updatedAtMicros,
  }) {
    final digest = _digestMap(normalizedMap);
    if (_lastSyncedDocDigest[ref.path] != digest) {
      _lastSyncedDocDigest[ref.path] = digest;
      _digestsDirty = true;
    }
    if (updatedAtMicros != null) {
      _lastCheckedUpdatedAtMicros[ref.path] = updatedAtMicros;
    }
  }

  FirebaseFirestore? _resolveFirestore(String userId) {
    if (Firebase.apps.isEmpty) return null;
    final fbUser = FirebaseAuth.instance.currentUser;
    if (fbUser == null || fbUser.uid != userId) return null;
    return _firestore ?? FirebaseFirestore.instance;
  }

  @override
  Future<UserSyncSnapshot?> pullUserSnapshot(String userId) async {
    final fs = _resolveFirestore(userId);
    if (fs == null) return null;

    try {
      final userRef = fs.collection('users').doc(userId);
      await _loadDigests();
      final cursor = await PullCursor.load(_scope(userId));
      final snaps = await Future.wait([
        for (final name in const [
          'households',
          'pets',
          'events',
          'reminders',
          'activitySubcategories',
        ])
          cursor.fetch(name, userRef.collection(name)),
      ]).timeout(const Duration(seconds: 12));
      final results = await _localize(snaps);

      final households = <Household>[
        for (final doc in results[0])
          () {
            final parsed = _householdFromMap(
              doc.id,
              doc.data(),
              fallbackUserId: userId,
            );
            _recordPulledDigest(
              doc.reference,
              _householdToMap(parsed, parsed.createdBy ?? userId),
            );
            return parsed;
          }(),
      ];
      final pets = <Pet>[
        for (final doc in results[1])
          () {
            final parsed = _petFromMap(
              doc.id,
              doc.data(),
              fallbackUserId: userId,
            );
            _recordPulledDigest(
              doc.reference,
              _petToMap(
                parsed,
                parsed.createdBy ?? userId,
                omitPhotoRef: _isOversizedInlineMedia(parsed.photoRef),
              ),
            );
            return parsed;
          }(),
      ];
      final events = <Event>[
        for (final doc in results[2])
          () {
            final parsed = _eventFromMap(
              doc.id,
              doc.data(),
              fallbackUserId: userId,
            );
            _recordPulledDigest(
              doc.reference,
              _eventToMap(
                parsed,
                parsed.createdBy ?? userId,
                omitMediaRef: _isOversizedInlineMedia(parsed.mediaRef),
              ),
            );
            return parsed;
          }(),
      ];
      final reminders = <Reminder>[
        for (final doc in results[3])
          () {
            final parsed = _reminderFromMap(
              doc.id,
              doc.data(),
              fallbackUserId: userId,
            );
            _recordPulledDigest(
              doc.reference,
              _reminderToMap(parsed, parsed.createdBy ?? userId),
            );
            return parsed;
          }(),
      ];
      final activitySubcategories = <ActivitySubcategory>[
        for (final doc in results[4])
          () {
            final parsed = _activitySubcategoryFromMap(
              doc.id,
              doc.data(),
              fallbackUserId: userId,
            );
            _recordPulledDigest(
              doc.reference,
              _activitySubcategoryToMap(parsed, parsed.createdBy ?? userId),
            );
            return parsed;
          }(),
      ];

      final pulled = UserSyncSnapshot(
        households: households,
        pets: pets,
        events: events,
        reminders: reminders,
        activitySubcategories: activitySubcategories,
      );
      _cursors[pulled] = [cursor];
      return pulled;
    } catch (e) {
      debugPrint('Firestore pull failed for $userId: $e');
      return null;
    }
  }

  FirebaseFirestore? _resolveAnySignedInFirestore() {
    if (Firebase.apps.isEmpty) return null;
    if (FirebaseAuth.instance.currentUser == null) return null;
    return _firestore ?? FirebaseFirestore.instance;
  }

  /// Pulls a single shared/invited household and all its pets, events, and
  /// reminders from `users/{ownerUserId}`.
  Future<UserSyncSnapshot?> pullHouseholdSnapshot({
    required String ownerUserId,
    required String householdId,
  }) async {
    final fs = _resolveAnySignedInFirestore();
    if (fs == null || ownerUserId.isEmpty || householdId.isEmpty) return null;

    try {
      final ownerRef = fs.collection('users').doc(ownerUserId);
      await _loadDigests();
      final cursor = await PullCursor.load(_scope(ownerUserId, householdId));
      final householdDocFuture = ownerRef
          .collection('households')
          .doc(householdId)
          .get()
          .timeout(const Duration(seconds: 12));
      final petsFuture = cursor
          .fetch(
            'pets',
            ownerRef
                .collection('pets')
                .where('householdId', isEqualTo: householdId),
          )
          .timeout(const Duration(seconds: 12));
      final eventsFuture = cursor
          .fetch(
            'events',
            ownerRef
                .collection('events')
                .where('householdId', isEqualTo: householdId),
          )
          .timeout(const Duration(seconds: 12));
      final remindersFuture = cursor
          .fetch(
            'reminders',
            ownerRef
                .collection('reminders')
                .where('householdId', isEqualTo: householdId),
          )
          .timeout(const Duration(seconds: 12));
      final subcategoriesFuture = cursor
          .fetch(
            'activitySubcategories',
            ownerRef
                .collection('activitySubcategories')
                .where('householdId', isEqualTo: householdId),
          )
          .timeout(const Duration(seconds: 12));

      final householdSnap = await householdDocFuture;
      final petsSnap = await petsFuture;
      final eventsSnap = await eventsFuture;
      final remindersSnap = await remindersFuture;
      final subcategoriesSnap = await subcategoriesFuture;
      final docs = await _localize([
        petsSnap,
        eventsSnap,
        remindersSnap,
        subcategoriesSnap,
      ]);

      final households = <Household>[
        if (householdSnap.exists && householdSnap.data() != null)
          () {
            final parsed = _householdFromMap(
              householdSnap.id,
              householdSnap.data()!,
              fallbackUserId: ownerUserId,
            );
            _recordPulledDigest(
              householdSnap.reference,
              _householdToMap(parsed, parsed.createdBy ?? ownerUserId),
            );
            return parsed;
          }(),
      ];
      final pets = <Pet>[
        for (final doc in docs[0])
          () {
            final parsed = _petFromMap(
              doc.id,
              doc.data(),
              fallbackUserId: ownerUserId,
            );
            _recordPulledDigest(
              doc.reference,
              _petToMap(
                parsed,
                parsed.createdBy ?? ownerUserId,
                omitPhotoRef: _isOversizedInlineMedia(parsed.photoRef),
              ),
            );
            return parsed;
          }(),
      ];
      final events = <Event>[
        for (final doc in docs[1])
          () {
            final parsed = _eventFromMap(
              doc.id,
              doc.data(),
              fallbackUserId: ownerUserId,
            );
            _recordPulledDigest(
              doc.reference,
              _eventToMap(
                parsed,
                parsed.createdBy ?? ownerUserId,
                omitMediaRef: _isOversizedInlineMedia(parsed.mediaRef),
              ),
            );
            return parsed;
          }(),
      ];
      final reminders = <Reminder>[
        for (final doc in docs[2])
          () {
            final parsed = _reminderFromMap(
              doc.id,
              doc.data(),
              fallbackUserId: ownerUserId,
            );
            _recordPulledDigest(
              doc.reference,
              _reminderToMap(parsed, parsed.createdBy ?? ownerUserId),
            );
            return parsed;
          }(),
      ];
      final activitySubcategories = <ActivitySubcategory>[
        for (final doc in docs[3])
          () {
            final parsed = _activitySubcategoryFromMap(
              doc.id,
              doc.data(),
              fallbackUserId: ownerUserId,
            );
            _recordPulledDigest(
              doc.reference,
              _activitySubcategoryToMap(
                parsed,
                parsed.createdBy ?? ownerUserId,
              ),
            );
            return parsed;
          }(),
      ];

      final pulled = UserSyncSnapshot(
        households: households,
        pets: pets,
        events: events,
        reminders: reminders,
        activitySubcategories: activitySubcategories,
      );
      _cursors[pulled] = [cursor];
      return pulled;
    } catch (e) {
      debugPrint(
        'Firestore shared household pull failed ($ownerUserId/$householdId): $e',
      );
      return null;
    }
  }

  /// Pushes pets, events, and reminders belonging to a shared household back
  /// under `users/{ownerUserId}` so edits by invited members sync cleanly.
  Future<void> pushHouseholdSnapshot({
    required String ownerUserId,
    required String householdId,
    required String actingUserId,
    required UserSyncSnapshot snapshot,
    bool throwOnError = false,
    bool rethrowErrors = false,
    bool forceFullPush = false,
  }) async {
    final fs = _resolveAnySignedInFirestore();
    if (fs == null) {
      if (throwOnError || rethrowErrors) {
        throw StateError('Firestore unavailable');
      }
      return;
    }
    try {
      final ownerRef = fs.collection('users').doc(ownerUserId);
      await _loadDigests();
      final writes =
          <
            ({
              DocumentReference<Map<String, dynamic>> ref,
              Map<String, dynamic> data,
              bool merge,
              String digest,
              int updatedAtMicros,
            })
          >[];

      void maybeAddWrite(
        DocumentReference<Map<String, dynamic>> ref,
        Map<String, dynamic> Function() buildData, {
        required bool merge,
        required int updatedAtMicros,
      }) {
        if (!forceFullPush &&
            _lastCheckedUpdatedAtMicros[ref.path] == updatedAtMicros &&
            _lastSyncedDocDigest.containsKey(ref.path)) {
          return;
        }
        final data = buildData();
        final digest = _digestMap(data);
        if (!forceFullPush && _lastSyncedDocDigest[ref.path] == digest) {
          _lastCheckedUpdatedAtMicros[ref.path] = updatedAtMicros;
          return;
        }
        writes.add((
          ref: ref,
          data: data,
          merge: merge,
          digest: digest,
          updatedAtMicros: updatedAtMicros,
        ));
      }

      final sharedPets = snapshot.pets
          .where((p) => p.householdId == householdId)
          .toList();
      final sharedPetIds = {for (final p in sharedPets) p.id};

      for (final p in sharedPets) {
        final oversizedPhoto = _isOversizedInlineMedia(p.photoRef);
        maybeAddWrite(
          ownerRef.collection('pets').doc(p.id),
          () => _petToMap(p, actingUserId, omitPhotoRef: oversizedPhoto),
          merge: oversizedPhoto,
          updatedAtMicros: p.updatedAt.microsecondsSinceEpoch,
        );
      }
      for (final e in snapshot.events) {
        if (e.householdId != householdId || !sharedPetIds.contains(e.petId)) {
          continue;
        }
        final oversizedMedia = _isOversizedInlineMedia(e.mediaRef);
        maybeAddWrite(
          ownerRef.collection('events').doc(e.id),
          () => _eventToMap(e, actingUserId, omitMediaRef: oversizedMedia),
          merge: oversizedMedia,
          updatedAtMicros: e.updatedAt.microsecondsSinceEpoch,
        );
      }
      for (final subcategory in snapshot.activitySubcategories) {
        if (subcategory.householdId != householdId) continue;
        maybeAddWrite(
          ownerRef.collection('activitySubcategories').doc(subcategory.id),
          () => _activitySubcategoryToMap(subcategory, actingUserId),
          merge: false,
          updatedAtMicros: subcategory.updatedAt.microsecondsSinceEpoch,
        );
      }
      for (final r in snapshot.reminders) {
        if (r.householdId != householdId || !sharedPetIds.contains(r.petId)) {
          continue;
        }
        maybeAddWrite(
          ownerRef.collection('reminders').doc(r.id),
          () => _reminderToMap(r, actingUserId),
          merge: false,
          updatedAtMicros: r.updatedAt.microsecondsSinceEpoch,
        );
      }
      if (writes.isEmpty) {
        _sharedPushWatermarks['$ownerUserId|$householdId'] = DateTime.now();
        return;
      }
      final mediaError = await _uploadMedia(writes);

      for (var i = 0; i < writes.length; i += _batchLimit) {
        final batch = fs.batch();
        final end = (i + _batchLimit < writes.length)
            ? i + _batchLimit
            : writes.length;
        for (var j = i; j < end; j++) {
          final w = writes[j];
          if (w.merge) {
            batch.set(w.ref, w.data, SetOptions(merge: true));
          } else {
            batch.set(w.ref, w.data);
          }
        }
        if (throwOnError) {
          await batch.commit().timeout(const Duration(seconds: 12));
        } else {
          await batch.commit();
        }
      }
      if (throwOnError) {
        await fs.waitForPendingWrites().timeout(const Duration(seconds: 10));
      }
      for (final w in writes) {
        if (_lastSyncedDocDigest[w.ref.path] != w.digest) {
          _lastSyncedDocDigest[w.ref.path] = w.digest;
          _digestsDirty = true;
        }
        _lastCheckedUpdatedAtMicros[w.ref.path] = w.updatedAtMicros;
      }
      await _saveDigests();
      if (mediaError != null) throw mediaError;
      _sharedPushWatermarks['$ownerUserId|$householdId'] = DateTime.now();
    } catch (e) {
      debugPrint(
        'Firestore shared household push failed ($ownerUserId/$householdId): $e',
      );
      if (throwOnError || rethrowErrors) rethrow;
    }
  }

  @override
  Future<void> pushUserSnapshot(
    String userId,
    UserSyncSnapshot snapshot, {
    bool throwOnError = false,
    bool rethrowErrors = false,
    bool includeAllOwners = false,
    bool perDocument = false,
    bool forceFullPush = false,
  }) async {
    final fs = _resolveFirestore(userId);
    if (fs == null) {
      if (throwOnError || rethrowErrors) {
        throw StateError('Firestore unavailable for $userId');
      }
      return;
    }

    try {
      final userRef = fs.collection('users').doc(userId);
      await _loadDigests();
      final writes =
          <
            ({
              DocumentReference<Map<String, dynamic>> ref,
              Map<String, dynamic> data,
              bool merge,
              String digest,
              int updatedAtMicros,
            })
          >[];

      void maybeAddCandidate(
        DocumentReference<Map<String, dynamic>> ref,
        Map<String, dynamic> Function() buildData, {
        required bool merge,
        required int updatedAtMicros,
      }) {
        if (!forceFullPush &&
            !includeAllOwners &&
            _lastCheckedUpdatedAtMicros[ref.path] == updatedAtMicros &&
            _lastSyncedDocDigest.containsKey(ref.path)) {
          return;
        }
        final data = buildData();
        if (includeAllOwners &&
            ref.parent.id == 'households' &&
            data.containsKey('createdBy')) {
          // A household found under another account is claimed by this account:
          // the rules require a household's createdBy to be its owner. Other
          // records keep their creator (members create records too); see
          // _writeEachReportingFailures for the fallback.
          data['createdBy'] = userId;
        }
        final digest = _digestMap(data);
        if (!forceFullPush && _lastSyncedDocDigest[ref.path] == digest) {
          _lastCheckedUpdatedAtMicros[ref.path] = updatedAtMicros;
          return;
        }
        writes.add((
          ref: ref,
          data: data,
          merge: merge,
          digest: digest,
          updatedAtMicros: updatedAtMicros,
        ));
      }

      final ownedHouseholds = snapshot.households
          .where((h) => includeAllOwners || h.createdBy == userId)
          .toList();
      final ownedHouseholdIds = {for (final h in ownedHouseholds) h.id};
      final ownedPets = snapshot.pets
          .where((p) => ownedHouseholdIds.contains(p.householdId))
          .toList();
      final ownedPetIds = {for (final p in ownedPets) p.id};

      for (final h in ownedHouseholds) {
        maybeAddCandidate(
          userRef.collection('households').doc(h.id),
          () => _householdToMap(h, userId),
          merge: true,
          updatedAtMicros: h.updatedAt.microsecondsSinceEpoch,
        );
      }
      for (final p in ownedPets) {
        final oversizedPhoto = _isOversizedInlineMedia(p.photoRef);
        maybeAddCandidate(
          userRef.collection('pets').doc(p.id),
          () => _petToMap(p, userId, omitPhotoRef: oversizedPhoto),
          merge: oversizedPhoto,
          updatedAtMicros: p.updatedAt.microsecondsSinceEpoch,
        );
      }
      for (final e in snapshot.events) {
        if (!ownedHouseholdIds.contains(e.householdId) ||
            !ownedPetIds.contains(e.petId)) {
          continue;
        }
        final oversizedMedia = _isOversizedInlineMedia(e.mediaRef);
        maybeAddCandidate(
          userRef.collection('events').doc(e.id),
          () => _eventToMap(e, userId, omitMediaRef: oversizedMedia),
          merge: oversizedMedia,
          updatedAtMicros: e.updatedAt.microsecondsSinceEpoch,
        );
      }
      for (final subcategory in snapshot.activitySubcategories) {
        if (!ownedHouseholdIds.contains(subcategory.householdId)) continue;
        maybeAddCandidate(
          userRef.collection('activitySubcategories').doc(subcategory.id),
          () => _activitySubcategoryToMap(subcategory, userId),
          merge: false,
          updatedAtMicros: subcategory.updatedAt.microsecondsSinceEpoch,
        );
      }
      for (final r in snapshot.reminders) {
        if (!ownedHouseholdIds.contains(r.householdId) ||
            !ownedPetIds.contains(r.petId)) {
          continue;
        }
        maybeAddCandidate(
          userRef.collection('reminders').doc(r.id),
          () => _reminderToMap(r, userId),
          merge: false,
          updatedAtMicros: r.updatedAt.microsecondsSinceEpoch,
        );
      }

      if (writes.isEmpty) {
        if (throwOnError) {
          await fs.waitForPendingWrites().timeout(const Duration(seconds: 10));
        }
        _userPushWatermarks[userId] = DateTime.now();
        return;
      }
      final mediaError = await _uploadMedia(writes);
      if (includeAllOwners && perDocument) {
        try {
          await _writeEachReportingFailures(
            writes,
            userId,
            onDocSuccess: (path, digest) {
              if (_lastSyncedDocDigest[path] != digest) {
                _lastSyncedDocDigest[path] = digest;
                _digestsDirty = true;
              }
            },
          );
        } finally {
          await _saveDigests();
        }
        if (mediaError != null) throw mediaError;
        _userPushWatermarks[userId] = DateTime.now();
        return;
      }

      for (var i = 0; i < writes.length; i += _batchLimit) {
        final batch = fs.batch();
        final end = (i + _batchLimit < writes.length)
            ? i + _batchLimit
            : writes.length;
        for (var j = i; j < end; j++) {
          final w = writes[j];
          if (w.merge) {
            batch.set(w.ref, w.data, SetOptions(merge: true));
          } else {
            batch.set(w.ref, w.data);
          }
        }
        if (throwOnError) {
          await batch.commit().timeout(const Duration(seconds: 12));
        } else {
          await batch.commit();
        }
      }
      if (throwOnError) {
        await fs.waitForPendingWrites().timeout(const Duration(seconds: 10));
      }
      for (final w in writes) {
        if (_lastSyncedDocDigest[w.ref.path] != w.digest) {
          _lastSyncedDocDigest[w.ref.path] = w.digest;
          _digestsDirty = true;
        }
        _lastCheckedUpdatedAtMicros[w.ref.path] = w.updatedAtMicros;
      }
      await _saveDigests();
      if (mediaError != null) throw mediaError;
      _userPushWatermarks[userId] = DateTime.now();
    } catch (e) {
      debugPrint('Firestore push failed for $userId: $e');
      if (throwOnError || rethrowErrors) rethrow;
    }
  }

  /// Manual backup path: writes each document on its own so one rejected
  /// document (for example by security rules) cannot sink a whole batch, and
  /// reports exactly which documents failed. A record whose createdBy is
  /// another account is written as-is first (members legitimately create
  /// records); only if the rules reject that is it written again with
  /// [userId] as creator.
  static Future<void> _writeEachReportingFailures(
    List<
      ({
        DocumentReference<Map<String, dynamic>> ref,
        Map<String, dynamic> data,
        bool merge,
        String digest,
        int updatedAtMicros,
      })
    >
    writes,
    String userId, {
    void Function(String path, String digest)? onDocSuccess,
  }) async {
    Future<void> write(
      DocumentReference<Map<String, dynamic>> ref,
      Map<String, dynamic> data,
      bool merge,
    ) {
      final future = merge
          ? ref.set(data, SetOptions(merge: true))
          : ref.set(data);
      return future.timeout(const Duration(seconds: 15));
    }

    final failures = <String>[];
    for (var i = 0; i < writes.length; i += 10) {
      await Future.wait(
        writes.skip(i).take(10).map((w) async {
          try {
            try {
              await write(w.ref, w.data, w.merge);
              onDocSuccess?.call(w.ref.path, w.digest);
            } on FirebaseException catch (e) {
              final creator = w.data['createdBy'];
              if (e.code != 'permission-denied' ||
                  creator is! String ||
                  creator == userId) {
                rethrow;
              }
              final claimedData = {...w.data, 'createdBy': userId};
              await write(w.ref, claimedData, w.merge);
              onDocSuccess?.call(
                w.ref.path,
                _digestMap({...claimedData}..remove('syncedAt')),
              );
            }
          } on FirebaseException catch (e) {
            failures.add('${w.ref.path} [${e.code}]');
          } on TimeoutException {
            failures.add('${w.ref.path} [timeout]');
          }
        }),
      );
    }
    if (failures.isNotEmpty) {
      throw StateError(
        '${failures.length} of ${writes.length} documents could not be '
        'saved. First: ${failures.first}',
      );
    }
  }

  static bool _isOversizedInlineMedia(String? ref) {
    return ref != null && ref.length > _maxInlineMediaChars;
  }

  static DateTime _parseDateTime(dynamic raw, {DateTime? fallback}) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed;
    }
    return fallback ?? DateTime.now();
  }

  static DateTime? _parseNullableDateTime(dynamic raw) {
    if (raw == null) return null;
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  static Map<String, dynamic> _householdToMap(Household h, String userId) => {
    'id': h.id,
    'name': h.name,
    'createdBy': h.createdBy ?? userId,
    'createdAt': Timestamp.fromDate(h.createdAt),
    'updatedAt': Timestamp.fromDate(h.updatedAt),
    'deletedAt': h.deletedAt != null ? Timestamp.fromDate(h.deletedAt!) : null,
  };

  static Household _householdFromMap(
    String id,
    Map<String, dynamic> data, {
    required String fallbackUserId,
  }) {
    final now = DateTime.now();
    return Household(
      id: data['id'] as String? ?? id,
      name: data['name'] as String? ?? 'My household',
      createdBy: data['createdBy'] as String? ?? fallbackUserId,
      createdAt: _parseDateTime(data['createdAt'], fallback: now),
      updatedAt: _parseDateTime(data['updatedAt'], fallback: now),
      deletedAt: _parseNullableDateTime(data['deletedAt']),
    );
  }

  static Map<String, dynamic> _activitySubcategoryToMap(
    ActivitySubcategory item,
    String userId,
  ) => {
    'id': item.id,
    'householdId': item.householdId,
    'eventType': item.eventType.name,
    'nameEn': item.nameEn,
    'nameTh': item.nameTh,
    'createdBy': item.createdBy ?? userId,
    'createdAt': Timestamp.fromDate(item.createdAt),
    'updatedAt': Timestamp.fromDate(item.updatedAt),
    'deletedAt': item.deletedAt != null
        ? Timestamp.fromDate(item.deletedAt!)
        : null,
  };

  static ActivitySubcategory _activitySubcategoryFromMap(
    String id,
    Map<String, dynamic> data, {
    required String fallbackUserId,
  }) {
    final now = DateTime.now();
    final typeName = data['eventType'] as String? ?? '';
    return ActivitySubcategory(
      id: data['id'] as String? ?? id,
      householdId: data['householdId'] as String? ?? '',
      eventType: EventType.values.firstWhere(
        (type) => type.name == typeName,
        orElse: () => EventType.note,
      ),
      nameEn: data['nameEn'] as String? ?? '',
      nameTh: data['nameTh'] as String? ?? data['nameEn'] as String? ?? '',
      createdBy: data['createdBy'] as String? ?? fallbackUserId,
      createdAt: _parseDateTime(data['createdAt'], fallback: now),
      updatedAt: _parseDateTime(data['updatedAt'], fallback: now),
      deletedAt: _parseNullableDateTime(data['deletedAt']),
    );
  }

  static Map<String, dynamic> _petToMap(
    Pet p,
    String userId, {
    required bool omitPhotoRef,
  }) => {
    'id': p.id,
    'householdId': p.householdId,
    'name': p.name,
    'gender': p.gender,
    'species': p.species,
    'breed': p.breed,
    'birthDate': p.birthDate != null ? Timestamp.fromDate(p.birthDate!) : null,
    'adoptionDate': p.adoptionDate != null
        ? Timestamp.fromDate(p.adoptionDate!)
        : null,
    'sizeClass': p.sizeClass,
    'foodPortion': p.foodPortion,
    'microchip': p.microchip,
    if (!omitPhotoRef) 'photoRef': p.photoRef,
    'notes': p.notes,
    'passedAwayAt': p.passedAwayAt != null
        ? Timestamp.fromDate(p.passedAwayAt!)
        : null,
    'memorialNote': p.memorialNote,
    'createdBy': p.createdBy ?? userId,
    'createdAt': Timestamp.fromDate(p.createdAt),
    'updatedAt': Timestamp.fromDate(p.updatedAt),
    'deletedAt': p.deletedAt != null ? Timestamp.fromDate(p.deletedAt!) : null,
  };

  static Pet _petFromMap(
    String id,
    Map<String, dynamic> data, {
    required String fallbackUserId,
  }) {
    final now = DateTime.now();
    return Pet(
      id: data['id'] as String? ?? id,
      householdId: data['householdId'] as String? ?? '',
      name: data['name'] as String? ?? '',
      gender: data['gender'] as String?,
      species: data['species'] as String? ?? 'dog',
      breed: data['breed'] as String?,
      birthDate: _parseNullableDateTime(data['birthDate']),
      adoptionDate: _parseNullableDateTime(data['adoptionDate']),
      sizeClass: data['sizeClass'] as String?,
      foodPortion: data['foodPortion'] as String? ?? 'medium',
      microchip: data['microchip'] as String?,
      photoRef: data['photoRef'] as String?,
      notes: data['notes'] as String?,
      passedAwayAt: _parseNullableDateTime(data['passedAwayAt']),
      memorialNote: data['memorialNote'] as String?,
      createdBy: data['createdBy'] as String? ?? fallbackUserId,
      createdAt: _parseDateTime(data['createdAt'], fallback: now),
      updatedAt: _parseDateTime(data['updatedAt'], fallback: now),
      deletedAt: _parseNullableDateTime(data['deletedAt']),
    );
  }

  static Map<String, dynamic> _eventToMap(
    Event e,
    String userId, {
    required bool omitMediaRef,
  }) => {
    'id': e.id,
    'householdId': e.householdId,
    'petId': e.petId,
    'type': e.type.name,
    'subcategoryId': e.subcategoryId,
    'subtype': e.subcategoryId,
    'occurredAt': Timestamp.fromDate(e.occurredAt),
    'title': e.title,
    'note': e.note,
    'value': e.value,
    'amountMinor': e.amountMinor,
    'currency': e.currency,
    if (!omitMediaRef) 'mediaRef': e.mediaRef,
    'reminderId': e.reminderId,
    'groupId': e.groupId,
    'createdBy': e.createdBy ?? userId,
    'createdAt': Timestamp.fromDate(e.createdAt),
    'updatedAt': Timestamp.fromDate(e.updatedAt),
    'deletedAt': e.deletedAt != null ? Timestamp.fromDate(e.deletedAt!) : null,
  };

  static Event _eventFromMap(
    String id,
    Map<String, dynamic> data, {
    required String fallbackUserId,
  }) {
    final now = DateTime.now();
    final typeName = data['type'] as String? ?? '';
    final type = EventType.values.firstWhere(
      (t) => t.name == typeName,
      orElse: () => EventType.note,
    );
    return Event(
      id: data['id'] as String? ?? id,
      householdId: data['householdId'] as String? ?? '',
      petId: data['petId'] as String? ?? '',
      type: type,
      subtype: data['subcategoryId'] as String? ?? data['subtype'] as String?,
      occurredAt: _parseDateTime(data['occurredAt'], fallback: now),
      title: data['title'] as String? ?? '',
      note: data['note'] as String?,
      value: (data['value'] as num?)?.toDouble(),
      amountMinor: (data['amountMinor'] as num?)?.toInt(),
      currency: data['currency'] as String?,
      mediaRef: data['mediaRef'] as String?,
      reminderId: data['reminderId'] as String?,
      groupId: data['groupId'] as String?,
      createdBy: data['createdBy'] as String? ?? fallbackUserId,
      createdAt: _parseDateTime(data['createdAt'], fallback: now),
      updatedAt: _parseDateTime(data['updatedAt'], fallback: now),
      deletedAt: _parseNullableDateTime(data['deletedAt']),
    );
  }

  static Map<String, dynamic> _reminderToMap(Reminder r, String userId) => {
    'id': r.id,
    'householdId': r.householdId,
    'petId': r.petId,
    'title': r.title,
    'eventType': r.eventType.name,
    'subcategoryId': r.subcategoryId,
    'subtype': r.subcategoryId,
    'anchor': Timestamp.fromDate(r.anchor),
    'repeatEvery': r.repeatEvery,
    'repeatUnit': r.repeatUnit,
    'nextDue': Timestamp.fromDate(r.nextDue),
    'leadDays': r.leadDays,
    'leadMinutes': r.leadMinutes,
    'note': r.note,
    'status': r.status.name,
    'createdBy': r.createdBy ?? userId,
    'createdAt': Timestamp.fromDate(r.createdAt),
    'updatedAt': Timestamp.fromDate(r.updatedAt),
    'deletedAt': r.deletedAt != null ? Timestamp.fromDate(r.deletedAt!) : null,
  };

  static Reminder _reminderFromMap(
    String id,
    Map<String, dynamic> data, {
    required String fallbackUserId,
  }) {
    final now = DateTime.now();
    final eventTypeName = data['eventType'] as String? ?? '';
    final eventType = EventType.values.firstWhere(
      (t) => t.name == eventTypeName,
      orElse: () => EventType.note,
    );
    final statusName = data['status'] as String? ?? '';
    final status = ReminderStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => ReminderStatus.active,
    );
    return Reminder(
      id: data['id'] as String? ?? id,
      householdId: data['householdId'] as String? ?? '',
      petId: data['petId'] as String? ?? '',
      title: data['title'] as String? ?? '',
      eventType: eventType,
      subtype: data['subcategoryId'] as String? ?? data['subtype'] as String?,
      anchor: _parseDateTime(data['anchor'], fallback: now),
      repeatEvery: (data['repeatEvery'] as num?)?.toInt(),
      repeatUnit: data['repeatUnit'] as String?,
      nextDue: _parseDateTime(data['nextDue'], fallback: now),
      leadDays: (data['leadDays'] as num?)?.toInt() ?? 0,
      leadMinutes: (data['leadMinutes'] as num?)?.toInt(),
      note: data['note'] as String?,
      status: status,
      createdBy: data['createdBy'] as String? ?? fallbackUserId,
      createdAt: _parseDateTime(data['createdAt'], fallback: now),
      updatedAt: _parseDateTime(data['updatedAt'], fallback: now),
      deletedAt: _parseNullableDateTime(data['deletedAt']),
    );
  }
}

/// Coordinates bidirectional last-write-wins sync between local Drift SQLite
/// and [RemoteSyncAdapter] for the active signed-in user.
class FirestoreSyncCoordinator {
  FirestoreSyncCoordinator({
    required this._db,
    required this._adapter,
    this.onRemoteApplied,
    this.onEnsureRemoteAuth,
  }) {
    final adapter = _adapter;
    if (adapter is CloudFirestoreSyncAdapter) {
      adapter.localMediaRefs = _localMediaRefs;
    }
    _changesSub = _db.localChanges.listen((_) => _schedulePush());
    if (Firebase.apps.isNotEmpty) {
      _authSub = FirebaseAuth.instance.authStateChanges().listen((fbUser) {
        final active = _activeUserId;
        if (!_disposed &&
            fbUser != null &&
            active != null &&
            active.isNotEmpty &&
            fbUser.uid == active) {
          unawaited(syncForUser(active));
        }
      });
    }
  }

  final AppDatabase _db;
  final RemoteSyncAdapter _adapter;
  final VoidCallback? onRemoteApplied;
  final Future<void> Function(String userId)? onEnsureRemoteAuth;

  StreamSubscription<void>? _changesSub;
  StreamSubscription<User?>? _authSub;
  Timer? _debounceTimer;
  Timer? _retryTimer;
  Timer? _waitingTimer;
  int _retryAttempt = 0;

  /// Observable cloud-backup state (see [SyncStatus]).
  final ValueNotifier<SyncStatus> status = ValueNotifier<SyncStatus>(
    const SyncStatus(),
  );

  static const List<Duration> _retryBackoff = <Duration>[
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 45),
    Duration(minutes: 2),
    Duration(minutes: 5),
  ];

  String? _activeUserId;
  int _userEpoch = 0;
  bool _disposed = false;
  Future<void>? _inFlightSync;
  Completer<void>? _initialPullCompleter;
  String? _initialPullUserId;
  bool _initialPullDone = false;
  bool _initialPullSucceeded = false;
  bool _maintenanceRan = false;
  DateTime? _lastPullAt;
  final Map<String, String> _sharedHouseholds = <String, String>{};

  Future<Iterable<String?>> _localMediaRefs() async {
    final userId = _activeUserId;
    if (userId == null) return const [];
    return _db.getAllLocalMediaRefs(
      userId: userId,
      sharedHouseholdIds: _sharedHouseholds.keys.toSet(),
    );
  }

  bool _hydrating = false;

  /// Downloads pet avatar photos in the background after records are on screen.
  /// Event photos are intentionally NOT downloaded eagerly; they resolve lazily
  /// via [loadStoragePhotoOnDemand] when Timeline or Detail is opened/scrolled.
  Future<void> _hydratePhotos() async {
    final adapter = _adapter;
    final userId = _activeUserId;
    if (adapter is! CloudFirestoreSyncAdapter ||
        userId == null ||
        _hydrating ||
        _disposed) {
      return;
    }
    _hydrating = true;
    try {
      final pendingPets = await _db.getPetsWithPendingStoragePhotos(
        userId: userId,
        sharedHouseholdIds: _sharedHouseholds.keys.toSet(),
      );
      final jobs = <Future<void> Function()>[
        for (final pet in pendingPets)
          () async {
            final full = await adapter._media.toLocal(
              pet.photoRef,
              const {},
              download: true,
            );
            final now = await (_db.select(
              _db.pets,
            )..where((p) => p.id.equals(pet.id))).getSingleOrNull();
            if (full != null && now?.photoRef == pet.photoRef) {
              await _db.updatePetPhotoRefSilently(pet.id, full);
            }
          },
      ];
      for (var i = 0; i < jobs.length; i += 4) {
        if (_disposed || _activeUserId != userId) return;
        await Future.wait([
          for (final job in jobs.skip(i).take(4))
            job().catchError((Object e) {
              debugPrint('Photo download deferred: $e');
            }),
        ]);
      }
    } finally {
      _hydrating = false;
    }
  }

  /// Resolves a single `storage:<path>` event photo on demand:
  /// 1) checks photos already stored on device first,
  /// 2) falls back to downloading from Firebase Storage,
  /// 3) persists the downloaded `data:` URL into SQLite (preserving `#crop=`
  ///    fragments and sibling photos) so future opens load locally.
  Future<String?> loadStoragePhotoOnDemand(
    String storagePath, {
    String? eventId,
  }) async {
    final cleanPath = stripPhotoCropFragment(storagePath);
    final key = cleanPath.split('/').last;
    final onDevice = MediaStore.index(await _localMediaRefs());
    var localDataUrl = onDevice[key];

    if (localDataUrl == null) {
      final adapter = _adapter;
      if (adapter is CloudFirestoreSyncAdapter) {
        try {
          localDataUrl = await adapter._media.downloadSingle(cleanPath);
        } catch (e) {
          debugPrint('On-demand photo download failed for $cleanPath: $e');
          return null;
        }
      }
    }

    if (localDataUrl != null && eventId != null && !_disposed) {
      final current = await (_db.select(
        _db.events,
      )..where((e) => e.id.equals(eventId))).getSingleOrNull();
      final rawMedia = current?.mediaRef;
      if (rawMedia != null && rawMedia.contains(MediaStore.scheme)) {
        final updated = await MediaStore().toLocal(rawMedia, {
          key: localDataUrl,
        });
        if (updated != null && updated != rawMedia) {
          await _db.updateEventMediaRefSilently(eventId, updated);
        }
      }
    }
    return localDataUrl;
  }

  /// Pulls changes only, unless this device has no pets for the account yet.
  Future<UserSyncSnapshot?> _pullOwn(String userId) async {
    final adapter = _adapter;
    if (adapter is CloudFirestoreSyncAdapter &&
        !(await _db.hasAnyPetsForUser(userId))) {
      await adapter.resetCursor(userId);
    }
    return adapter.pullUserSnapshot(userId);
  }

  Future<UserSyncSnapshot?> _pullShared(
    CloudFirestoreSyncAdapter adapter,
    String ownerUserId,
    String householdId,
  ) async {
    if (!(await _db.hasAnyPetsInHousehold(householdId))) {
      await adapter.resetCursor(ownerUserId, householdId);
    }
    return adapter.pullHouseholdSnapshot(
      ownerUserId: ownerUserId,
      householdId: householdId,
    );
  }

  Future<void> _ensureRemoteAuth(String userId) async {
    if (_disposed || userId.isEmpty) return;
    if (Firebase.apps.isNotEmpty &&
        FirebaseAuth.instance.currentUser?.uid == userId) {
      return;
    }
    try {
      await onEnsureRemoteAuth?.call(userId);
    } catch (_) {
      // Non-fatal while offline; sync will retry when connectivity returns.
    }
  }

  void _completeInitialPull() {
    final completer = _initialPullCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  /// Waits until the initial remote pull for [userId] has completed (or failed)
  /// so callers do not create an empty household before remote data arrives.
  Future<void> waitForInitialPull(String userId) {
    if (_disposed || userId.isEmpty) return Future<void>.value();
    if (_activeUserId != userId) {
      setActiveUser(userId);
    }
    return _initialPullCompleter?.future ?? Future<void>.value();
  }

  bool get _mustConfirmInitialPull =>
      Firebase.apps.isNotEmpty && _adapter is CloudFirestoreSyncAdapter;

  /// One pull attempt for the initial sync. Returns `true` when Firestore
  /// answered (an empty answer counts: the account really has no data).
  Future<bool> _tryInitialPull(String userId, int epoch) async {
    try {
      await _ensureRemoteAuth(userId);
      final remote = await _pullOwn(userId);
      if (_disposed || epoch != _userEpoch || _activeUserId != userId) {
        return false;
      }
      if (remote == null) return false;
      await _mergeSnapshotIntoLocalDb(remote);
      _initialPullSucceeded = true;
      return true;
    } catch (e) {
      debugPrint('Initial pull attempt failed for $userId: $e');
      return false;
    }
  }

  /// Waits for the initial pull and, when it could not reach Firestore (auth
  /// not ready yet, timeout, offline), retries it a few times.
  ///
  /// Returns `false` only when real Firestore is in use and every attempt
  /// failed. Callers must then NOT create a new household: the account may
  /// already have one, and an empty one would be pushed and duplicated.
  Future<bool> confirmInitialPull(String userId) async {
    await waitForInitialPull(userId);
    if (!_mustConfirmInitialPull) return true;
    if (_initialPullUserId == userId && _initialPullSucceeded) return true;
    final epoch = _userEpoch;
    for (var attempt = 1; attempt <= 3; attempt++) {
      if (_disposed || epoch != _userEpoch || _activeUserId != userId) {
        return false;
      }
      if (await _tryInitialPull(userId, epoch)) return true;
      await Future<void>.delayed(Duration(seconds: attempt * 2));
    }
    unawaited(_recoverInitialPull(userId, epoch));
    return false;
  }

  /// Keeps trying in the background after [confirmInitialPull] gave up, then
  /// tells the app to rebuild the active household.
  Future<void> _recoverInitialPull(String userId, int epoch) async {
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(const Duration(seconds: 15));
      if (_disposed || epoch != _userEpoch || _activeUserId != userId) return;
      if (await _tryInitialPull(userId, epoch)) {
        onRemoteApplied?.call();
        return;
      }
    }
  }

  /// Registers invited/shared households (`householdId -> ownerUserId`) and
  /// pulls their pets, events, and reminders into local SQLite.
  Future<void> registerAndPullSharedHouseholds(
    Map<String, String> sharedHomeOwners,
  ) async {
    if (_disposed || sharedHomeOwners.isEmpty) return;
    final activeUid = _activeUserId;
    final epoch = _userEpoch;
    final cloudAdapter = _adapter;
    for (final entry in sharedHomeOwners.entries) {
      if (entry.key.isEmpty ||
          entry.value.isEmpty ||
          entry.value == activeUid) {
        continue;
      }
      _sharedHouseholds[entry.key] = entry.value;
      if (cloudAdapter is! CloudFirestoreSyncAdapter) continue;
      final remote = await _pullShared(cloudAdapter, entry.value, entry.key);
      if (_disposed || epoch != _userEpoch) return;
      if (remote == null) continue;
      await _mergeSnapshotIntoLocalDb(remote);

      if (activeUid != null && activeUid.isNotEmpty) {
        final mergedShared = await _db.getRecordsForHousehold(entry.key);
        if (mergedShared.pets.isNotEmpty ||
            mergedShared.events.isNotEmpty ||
            mergedShared.reminders.isNotEmpty ||
            mergedShared.activitySubcategories.isNotEmpty) {
          await cloudAdapter.pushHouseholdSnapshot(
            ownerUserId: entry.value,
            householdId: entry.key,
            actingUserId: activeUid,
            snapshot: mergedShared,
          );
        }
      }
    }
  }

  /// Best-effort flush of pending local changes (both owned and shared
  /// households) before sign-out. Returns `false` if offline; local SQLite
  /// data for [userId] remains preserved in either case.
  Future<bool> flushBeforeSignOut(String userId) async {
    if (_disposed || userId.isEmpty) return true;
    _debounceTimer?.cancel();
    try {
      await _ensureRemoteAuth(userId).timeout(const Duration(seconds: 2));
      final existingSync = _inFlightSync;
      if (existingSync != null) {
        await existingSync.timeout(const Duration(seconds: 2));
      }
      final existingPush = _inFlightPush;
      if (existingPush != null) {
        await existingPush.timeout(const Duration(seconds: 2));
      }
      await _pushOnce(
        userId,
        throwOnError: true,
      ).timeout(const Duration(seconds: 3));
      return true;
    } catch (e) {
      debugPrint('Pre-sign-out sync flush deferred for $userId: $e');
      return false;
    }
  }

  void setActiveUser(String? userId) {
    if (_disposed) return;
    if (_activeUserId == userId) return;
    _userEpoch++;
    _completeInitialPull();
    _sharedHouseholds.clear();
    _activeUserId = userId;
    _initialPullUserId = userId;
    _initialPullDone = false;
    _initialPullSucceeded = false;
    _maintenanceRan = false;
    _lastPullAt = null;
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    _waitingTimer?.cancel();
    _retryAttempt = 0;
    status.value = const SyncStatus();
    if (userId != null && userId.isNotEmpty) {
      _initialPullCompleter = Completer<void>();
      unawaited(syncForUser(userId));
    } else {
      _initialPullCompleter = null;
    }
  }

  void _schedulePush() {
    final userId = _activeUserId;
    if (_disposed || userId == null || userId.isEmpty) return;
    _markPending();
    if (!_initialPullDone || _initialPullUserId != userId) return;
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 1500), () {
      if (!_disposed && _activeUserId == userId) {
        unawaited(_pushOnly(userId, skipPullIfRecent: true));
      }
    });
  }

  bool _pushInFlight = false;
  bool _pushDirty = false;
  Future<void>? _inFlightPush;

  static bool _isRemoteOrInlineRef(String ref) {
    final lower = ref.trim().toLowerCase();
    return lower.startsWith(MediaStore.scheme) ||
        lower.startsWith('data:') ||
        lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('blob:') ||
        isExistingManagedMediaFile(ref);
  }

  static bool _containsLocalFileRef(String rawMediaRef) {
    for (final ref in decodeEventMediaRefs(rawMediaRef)) {
      if (!_isRemoteOrInlineRef(ref)) return true;
    }
    return false;
  }

  Future<UserSyncSnapshot> _migrateLocalPhotosInSnapshot(
    UserSyncSnapshot snapshot,
  ) async {
    var changed = false;
    final migratedPets = <Pet>[];
    for (final pet in snapshot.pets) {
      final raw = pet.photoRef?.trim();
      if (raw != null && raw.isNotEmpty) {
        if (!_isRemoteOrInlineRef(raw)) {
          final migrated = await normalizeMediaRefForSync(
            raw,
            maxSingleBytes: 250 * 1024,
          );
          if (migrated != null) {
            final stored = await offloadMediaRefsToDisk(migrated) ?? migrated;
            await _db.updatePetPhotoRefSilently(pet.id, stored);
            migratedPets.add(pet.copyWith(photoRef: Value(stored)));
            changed = true;
            continue;
          }
        } else if (raw.contains('data:')) {
          final offloaded = await offloadMediaRefsToDisk(raw);
          if (offloaded != null && offloaded != raw) {
            await _db.updatePetPhotoRefSilently(pet.id, offloaded);
            migratedPets.add(pet.copyWith(photoRef: Value(offloaded)));
            changed = true;
            continue;
          }
        }
      }
      migratedPets.add(pet);
    }

    final migratedEvents = <Event>[];
    for (final event in snapshot.events) {
      final raw = event.mediaRef?.trim();
      if (raw != null && raw.isNotEmpty) {
        if (_containsLocalFileRef(raw)) {
          final migrated = await normalizeMediaRefForSync(raw);
          if (migrated != null) {
            final stored = await offloadMediaRefsToDisk(migrated) ?? migrated;
            await _db.updateEventMediaRefSilently(event.id, stored);
            migratedEvents.add(event.copyWith(mediaRef: Value(stored)));
            changed = true;
            continue;
          }
        } else if (raw.contains('data:')) {
          final offloaded = await offloadMediaRefsToDisk(raw);
          if (offloaded != null && offloaded != raw) {
            await _db.updateEventMediaRefSilently(event.id, offloaded);
            migratedEvents.add(event.copyWith(mediaRef: Value(offloaded)));
            changed = true;
            continue;
          }
        }
      }
      migratedEvents.add(event);
    }

    if (!changed) return snapshot;
    return UserSyncSnapshot(
      households: snapshot.households,
      pets: migratedPets,
      events: migratedEvents,
      reminders: snapshot.reminders,
      activitySubcategories: snapshot.activitySubcategories,
    );
  }

  Future<void> _mergeSnapshotIntoLocalDb(UserSyncSnapshot remote) async {
    await _db.transaction(() async {
      for (final h in remote.households) {
        await _db.upsertHouseholdFromRemote(h);
      }
      for (final p in remote.pets) {
        await _db.upsertPetFromRemote(p);
      }
      for (final e in remote.events) {
        await _db.upsertEventFromRemote(e);
      }
      for (final r in remote.reminders) {
        await _db.upsertReminderFromRemote(r);
      }
      for (final item in remote.activitySubcategories) {
        await _db.upsertActivitySubcategoryFromRemote(item);
      }
    });
    final adapter = _adapter;
    if (adapter is CloudFirestoreSyncAdapter) await adapter.commitPull(remote);
    unawaited(_hydratePhotos());
  }

  /// Pulls remote records for [userId] (and any registered shared households)
  /// and merges them into local SQLite via LWW without triggering local-change
  /// notifications. Returns `true` if remote user households were received.
  Future<bool> _pullAndMergeRemote(String userId, int epoch) async {
    var hasRemoteHouseholds = false;
    final remote = await _pullOwn(userId);
    if (_disposed ||
        epoch != _userEpoch ||
        (_activeUserId != null && _activeUserId != userId)) {
      return false;
    }
    if (remote != null) {
      await _mergeSnapshotIntoLocalDb(remote);
      _lastPullAt = DateTime.now();
      hasRemoteHouseholds = remote.households.isNotEmpty;
    }
    final adapter = _adapter;
    if (adapter is CloudFirestoreSyncAdapter && _sharedHouseholds.isNotEmpty) {
      for (final entry in Map<String, String>.from(_sharedHouseholds).entries) {
        final sharedRemote = await _pullShared(adapter, entry.value, entry.key);
        if (_disposed ||
            epoch != _userEpoch ||
            (_activeUserId != null && _activeUserId != userId)) {
          return hasRemoteHouseholds;
        }
        if (sharedRemote != null) {
          await _mergeSnapshotIntoLocalDb(sharedRemote);
        }
      }
    }
    return hasRemoteHouseholds;
  }

  Future<void> _pushOnce(
    String userId, {
    bool throwOnError = false,
    bool surfaceErrors = false,
    bool includeAllOwners = false,
    bool forceFullPush = false,
  }) async {
    await _ensureRemoteAuth(userId);
    final adapter = _adapter;
    final userWatermark =
        (!includeAllOwners &&
            !forceFullPush &&
            adapter is CloudFirestoreSyncAdapter)
        ? adapter.pushWatermarkForUser(userId)
        : null;
    final rawSnapshot = includeAllOwners
        ? await _db.getAllLocalRecords(
            forUserId: userId,
            excludeHouseholdIds: _sharedHouseholds.keys.toSet(),
          )
        : (userWatermark != null
              ? await _db.getRecordsForUserUpdatedSince(userId, userWatermark)
              : await _db.getAllRecordsForUser(userId));
    final snapshot = await _migrateLocalPhotosInSnapshot(rawSnapshot);
    if (!snapshot.isEmpty || throwOnError) {
      if (adapter is CloudFirestoreSyncAdapter) {
        await adapter.pushUserSnapshot(
          userId,
          snapshot,
          throwOnError: throwOnError,
          rethrowErrors: surfaceErrors,
          includeAllOwners: includeAllOwners,
          perDocument: includeAllOwners,
          forceFullPush: forceFullPush,
        );
      } else if (!snapshot.isEmpty) {
        await adapter.pushUserSnapshot(userId, snapshot);
      }
    }

    if (adapter is CloudFirestoreSyncAdapter && _sharedHouseholds.isNotEmpty) {
      for (final entry in Map<String, String>.from(_sharedHouseholds).entries) {
        final sharedWatermark = !forceFullPush
            ? adapter.pushWatermarkForShared(entry.value, entry.key)
            : null;
        final rawShared = sharedWatermark != null
            ? await _db.getRecordsForHouseholdUpdatedSince(
                entry.key,
                sharedWatermark,
              )
            : await _db.getRecordsForHousehold(entry.key);
        if (rawShared.pets.isEmpty &&
            rawShared.events.isEmpty &&
            rawShared.reminders.isEmpty &&
            rawShared.activitySubcategories.isEmpty) {
          continue;
        }
        final sharedSnapshot = await _migrateLocalPhotosInSnapshot(rawShared);
        await adapter.pushHouseholdSnapshot(
          ownerUserId: entry.value,
          householdId: entry.key,
          actingUserId: userId,
          snapshot: sharedSnapshot,
          throwOnError: throwOnError,
          rethrowErrors: surfaceErrors,
          forceFullPush: forceFullPush,
        );
      }
    }
  }

  /// Manual "back up now": claims unclaimed local records, pulls newer remote
  /// changes, then pushes every local record owned by or claimable for this
  /// user with per-document fallback, waits for the server, and updates
  /// [status]. Returns `false` if it could not complete.
  Future<bool> backupNow() async {
    final userId = _activeUserId;
    if (_disposed || userId == null || userId.isEmpty) return false;
    if (!_initialPullDone || _initialPullUserId != userId) {
      await waitForInitialPull(userId);
    }
    if (_disposed || _activeUserId != userId) return false;
    final epoch = _userEpoch;
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    final inFlight = _inFlightPush;
    if (inFlight != null) {
      try {
        await inFlight;
      } catch (_) {}
    }
    _setStatus(epoch, phase: SyncPhase.syncing);
    try {
      await _db.claimLocalDataForUser(
        userId,
        claimLocalEmailRecords: true,
        notify: false,
      );
      final adapter = _adapter;
      if (adapter is CloudFirestoreSyncAdapter) await adapter.resetAllCursors();
      await _pullAndMergeRemote(userId, epoch);
      await _pushOnce(
        userId,
        throwOnError: true,
        surfaceErrors: true,
        includeAllOwners: true,
        forceFullPush: true,
      ).timeout(const Duration(seconds: 120));
      await _onPushSuccess(userId, epoch);
      return true;
    } catch (e) {
      debugPrint('Manual backup failed for $userId: $e');
      _onPushFailure(userId, epoch, e);
      return false;
    }
  }

  void _setStatus(
    int epoch, {
    SyncPhase? phase,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
    bool clearLastSyncedAt = false,
    int? unsyncablePets,
  }) {
    if (_disposed || epoch != _userEpoch) return;
    status.value = status.value.copyWith(
      phase: phase,
      lastSyncedAt: lastSyncedAt,
      lastError: lastError,
      clearError: clearError,
      clearLastSyncedAt: clearLastSyncedAt,
      unsyncablePets: unsyncablePets,
    );
  }

  /// Local data changed: it is not backed up until a push is acknowledged.
  void _markPending() {
    final phase = status.value.phase;
    if (phase == SyncPhase.syncing || phase == SyncPhase.pending) return;
    _setStatus(_userEpoch, phase: SyncPhase.pending);
  }

  Future<void> _onPushSuccess(String userId, int epoch) async {
    _retryAttempt = 0;
    _retryTimer?.cancel();
    var unsyncable = 0;
    try {
      final stray = await _db.getUnsyncablePets(
        userId,
        sharedHouseholdIds: _sharedHouseholds.keys.toSet(),
      );
      unsyncable = stray.length;
      if (unsyncable > 0) {
        debugPrint(
          'Sync: $unsyncable pet(s) are in households not owned by $userId '
          'and not registered as shared; they are NOT pushed: '
          '${stray.map((p) => '${p.id}@${p.householdId}').join(', ')}',
        );
      }
    } catch (_) {}
    _setStatus(
      epoch,
      phase: SyncPhase.synced,
      lastSyncedAt: DateTime.now(),
      clearError: true,
      unsyncablePets: unsyncable,
    );
    if (!_maintenanceRan && !_disposed && epoch == _userEpoch) {
      _maintenanceRan = true;
      unawaited(
        _db.purgeExpiredTombstones().catchError((Object _) => 0),
      );
      unawaited(
        _db.pruneOrphanedLocalMediaFiles().catchError((Object _) {}),
      );
    }
  }

  void _onPushFailure(String userId, int epoch, Object error) {
    _setStatus(
      epoch,
      phase: SyncPhase.error,
      lastError: error.toString(),
      clearLastSyncedAt: true,
    );
    if (_disposed || epoch != _userEpoch) return;
    final delay =
        _retryBackoff[_retryAttempt.clamp(0, _retryBackoff.length - 1)];
    _retryAttempt++;
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (!_disposed && _activeUserId == userId && epoch == _userEpoch) {
        unawaited(_pushOnly(userId));
      }
    });
  }

  /// Performs a full pull + push sync when the app resumes from background so
  /// edits made on other devices or by household members appear promptly.
  Future<void> onAppResumed() async {
    final userId = _activeUserId;
    if (_disposed || userId == null || userId.isEmpty) return;
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    await syncForUser(userId);
  }

  /// Pushes pending local changes right away (skips the debounce). Call when
  /// the app goes to the background; pass [force] for a manual "back up now".
  Future<void> flushNow({bool force = false}) async {
    final userId = _activeUserId;
    if (_disposed || userId == null || userId.isEmpty) return;
    if (!_initialPullDone || _initialPullUserId != userId) return;
    if (!force && status.value.isHealthy) return;
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    await _pushOnly(userId);
  }

  /// Pushes all local records owned by [userId] and any registered shared
  /// households. Changes made while a push is in flight coalesce into one
  /// follow-up push. When [pullFirst] is true, merges newer remote edits first.
  Future<void> _pushOnly(
    String userId, {
    bool pullFirst = true,
    bool skipPullIfRecent = false,
  }) async {
    final epoch = _userEpoch;
    if (_disposed ||
        epoch != _userEpoch ||
        (_activeUserId != null && _activeUserId != userId) ||
        (_db.currentUserId != null && _db.currentUserId != userId)) {
      return;
    }
    if (_pushInFlight) {
      _pushDirty = true;
      return;
    }
    final lastPullAt = _lastPullAt;
    final shouldPullFirst =
        pullFirst &&
        !(skipPullIfRecent &&
            _adapter is CloudFirestoreSyncAdapter &&
            lastPullAt != null &&
            DateTime.now().difference(lastPullAt) <
                const Duration(seconds: 30));
    _pushInFlight = true;
    final future = () async {
      var completed = false;
      _setStatus(epoch, phase: SyncPhase.syncing);
      // A commit offline waits for the server; show "waiting" instead of
      // an endless "syncing" spinner.
      _waitingTimer?.cancel();
      _waitingTimer = Timer(const Duration(seconds: 15), () {
        if (_pushInFlight && epoch == _userEpoch && !_disposed) {
          _setStatus(epoch, phase: SyncPhase.pending);
        }
      });
      try {
        do {
          _pushDirty = false;
          if (_disposed ||
              epoch != _userEpoch ||
              (_activeUserId != null && _activeUserId != userId) ||
              (_db.currentUserId != null && _db.currentUserId != userId)) {
            break;
          }
          if (shouldPullFirst) {
            try {
              final hasRemote = await _pullAndMergeRemote(userId, epoch);
              if (_disposed ||
                  epoch != _userEpoch ||
                  (_activeUserId != null && _activeUserId != userId) ||
                  (_db.currentUserId != null && _db.currentUserId != userId)) {
                break;
              }
              if (hasRemote) {
                onRemoteApplied?.call();
              }
            } catch (_) {
              // Offline or transient pull error; still attempt push.
            }
          }
          await _pushOnce(userId, surfaceErrors: true);
          completed = true;
        } while (_pushDirty);
        if (completed && !_disposed && epoch == _userEpoch) {
          await _onPushSuccess(userId, epoch);
        }
      } catch (e) {
        debugPrint('Debounced sync push failed for $userId: $e');
        _onPushFailure(userId, epoch, e);
      } finally {
        _waitingTimer?.cancel();
        _pushInFlight = false;
      }
    }();
    _inFlightPush = future.whenComplete(() {
      if (identical(_inFlightPush, future)) _inFlightPush = null;
    });
    await _inFlightPush;
  }

  /// Pulls remote records for [userId] into local SQLite (in foreign-key
  /// order), then pushes local records owned by [userId] back to remote.
  Future<void> syncForUser(String userId) {
    final epoch = _userEpoch;
    final existing = _inFlightSync;
    if (existing != null) {
      return existing.then((_) {
        if (!_disposed &&
            epoch == _userEpoch &&
            (_activeUserId == null || _activeUserId == userId)) {
          return _performSync(userId);
        }
      });
    }
    final future = _performSync(userId);
    _inFlightSync = future.whenComplete(() {
      if (identical(_inFlightSync, future)) {
        _inFlightSync = null;
      }
    });
    return _inFlightSync!;
  }

  Future<void> _performSync(String userId) async {
    final epoch = _userEpoch;
    var hasRemoteHouseholds = false;
    try {
      await _ensureRemoteAuth(userId);
      try {
        final remote = await _pullOwn(userId);
        if (_disposed ||
            epoch != _userEpoch ||
            (_activeUserId != null && _activeUserId != userId)) {
          return;
        }
        if (remote != null) {
          await _mergeSnapshotIntoLocalDb(remote);
          _lastPullAt = DateTime.now();
          hasRemoteHouseholds = remote.households.isNotEmpty;
          if (_initialPullUserId == userId) _initialPullSucceeded = true;
        }
      } finally {
        if (_initialPullUserId == userId) {
          _initialPullDone = true;
          _completeInitialPull();
        }
      }
      if (hasRemoteHouseholds) {
        onRemoteApplied?.call();
      }
      if (_disposed ||
          epoch != _userEpoch ||
          (_activeUserId != null && _activeUserId != userId)) {
        return;
      }
      if (_sharedHouseholds.isNotEmpty) {
        await registerAndPullSharedHouseholds(
          Map<String, String>.from(_sharedHouseholds),
        );
      }
      if (_disposed ||
          epoch != _userEpoch ||
          (_activeUserId != null && _activeUserId != userId)) {
        return;
      }
      await _pushOnly(userId, pullFirst: false);
    } catch (e) {
      debugPrint('Sync failed for $userId: $e');
    }
  }

  void dispose() {
    _disposed = true;
    _completeInitialPull();
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    _waitingTimer?.cancel();
    _changesSub?.cancel();
    _authSub?.cancel();
  }
}

final remoteSyncAdapterProvider = Provider<RemoteSyncAdapter>((ref) {
  return CloudFirestoreSyncAdapter();
});

final Provider<FirestoreSyncCoordinator> firestoreSyncProvider =
    Provider<FirestoreSyncCoordinator>((ref) {
      final db = ref.watch(appDatabaseProvider);
      final adapter = ref.watch(remoteSyncAdapterProvider);
      final coordinator = FirestoreSyncCoordinator(
        db: db,
        adapter: adapter,
        onRemoteApplied: () {
          Future.microtask(() => ref.invalidate(localHouseholdIdProvider));
        },
        onEnsureRemoteAuth: (uid) =>
            ref.read(authProvider.notifier).ensureFirebaseSessionForUser(uid),
      );
      configureStoragePhotoResolver(coordinator.loadStoragePhotoOnDemand);
      ref.onDispose(() {
        configureStoragePhotoResolver(null);
        coordinator.dispose();
      });

      final userId = ref.watch(authProvider.select((s) => s.user?.id));
      coordinator.setActiveUser(userId);
      return coordinator;
    });
