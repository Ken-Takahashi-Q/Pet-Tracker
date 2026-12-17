import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_provider.dart';
import '../../domain/activity_subcategory.dart';
import '../local/app_database.dart';
import '../local/database_providers.dart';
import '../local/tables.dart';
import 'sync_status.dart';

/// Abstraction over remote sync storage so sync behavior can be unit-tested
/// with an in-memory fake without live Firebase.
abstract class RemoteSyncAdapter {
  Future<UserSyncSnapshot?> pullUserSnapshot(String userId);
  Future<void> pushUserSnapshot(String userId, UserSyncSnapshot snapshot);
}

/// Cloud Firestore implementation storing per-user subcollections under
/// `users/{userId}/{households,pets,events,reminders}`.
class CloudFirestoreSyncAdapter implements RemoteSyncAdapter {
  CloudFirestoreSyncAdapter({this._firestore});

  final FirebaseFirestore? _firestore;

  static const int _maxInlineMediaChars = 700000;
  static const int _batchLimit = 450;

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
      final results = await Future.wait([
        userRef.collection('households').get(),
        userRef.collection('pets').get(),
        userRef.collection('events').get(),
        userRef.collection('reminders').get(),
        userRef.collection('activitySubcategories').get(),
      ]).timeout(const Duration(seconds: 12));

      final households = <Household>[
        for (final doc in results[0].docs)
          _householdFromMap(doc.id, doc.data(), fallbackUserId: userId),
      ];
      final pets = <Pet>[
        for (final doc in results[1].docs)
          _petFromMap(doc.id, doc.data(), fallbackUserId: userId),
      ];
      final events = <Event>[
        for (final doc in results[2].docs)
          _eventFromMap(doc.id, doc.data(), fallbackUserId: userId),
      ];
      final reminders = <Reminder>[
        for (final doc in results[3].docs)
          _reminderFromMap(doc.id, doc.data(), fallbackUserId: userId),
      ];
      final activitySubcategories = <ActivitySubcategory>[
        for (final doc in results[4].docs)
          _activitySubcategoryFromMap(doc.id, doc.data(), fallbackUserId: userId),
      ];

      return UserSyncSnapshot(
        households: households,
        pets: pets,
        events: events,
        reminders: reminders,
        activitySubcategories: activitySubcategories,
      );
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
      final householdDocFuture = ownerRef
          .collection('households')
          .doc(householdId)
          .get()
          .timeout(const Duration(seconds: 12));
      final petsFuture = ownerRef
          .collection('pets')
          .where('householdId', isEqualTo: householdId)
          .get()
          .timeout(const Duration(seconds: 12));
      final eventsFuture = ownerRef
          .collection('events')
          .where('householdId', isEqualTo: householdId)
          .get()
          .timeout(const Duration(seconds: 12));
      final remindersFuture = ownerRef
          .collection('reminders')
          .where('householdId', isEqualTo: householdId)
          .get()
          .timeout(const Duration(seconds: 12));
      final subcategoriesFuture = ownerRef
          .collection('activitySubcategories')
          .where('householdId', isEqualTo: householdId)
          .get()
          .timeout(const Duration(seconds: 12));

      final householdSnap = await householdDocFuture;
      final petsSnap = await petsFuture;
      final eventsSnap = await eventsFuture;
      final remindersSnap = await remindersFuture;
      final subcategoriesSnap = await subcategoriesFuture;

      final households = <Household>[
        if (householdSnap.exists && householdSnap.data() != null)
          _householdFromMap(
            householdSnap.id,
            householdSnap.data()!,
            fallbackUserId: ownerUserId,
          ),
      ];
      final pets = <Pet>[
        for (final doc in petsSnap.docs)
          _petFromMap(doc.id, doc.data(), fallbackUserId: ownerUserId),
      ];
      final events = <Event>[
        for (final doc in eventsSnap.docs)
          _eventFromMap(doc.id, doc.data(), fallbackUserId: ownerUserId),
      ];
      final reminders = <Reminder>[
        for (final doc in remindersSnap.docs)
          _reminderFromMap(doc.id, doc.data(), fallbackUserId: ownerUserId),
      ];
      final activitySubcategories = <ActivitySubcategory>[
        for (final doc in subcategoriesSnap.docs)
          _activitySubcategoryFromMap(doc.id, doc.data(), fallbackUserId: ownerUserId),
      ];

      return UserSyncSnapshot(
        households: households,
        pets: pets,
        events: events,
        reminders: reminders,
        activitySubcategories: activitySubcategories,
      );
    } catch (e) {
      debugPrint('Firestore shared household pull failed ($ownerUserId/$householdId): $e');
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
      final writes = <({
        DocumentReference<Map<String, dynamic>> ref,
        Map<String, dynamic> data,
        bool merge,
      })>[];

      final sharedPets = snapshot.pets
          .where((p) => p.householdId == householdId)
          .toList();
      final sharedPetIds = {for (final p in sharedPets) p.id};

      for (final p in sharedPets) {
        final oversizedPhoto = _isOversizedInlineMedia(p.photoRef);
        writes.add((
          ref: ownerRef.collection('pets').doc(p.id),
          data: _petToMap(p, actingUserId, omitPhotoRef: oversizedPhoto),
          merge: oversizedPhoto,
        ));
      }
      for (final e in snapshot.events) {
        if (e.householdId != householdId || !sharedPetIds.contains(e.petId)) {
          continue;
        }
        final oversizedMedia = _isOversizedInlineMedia(e.mediaRef);
        writes.add((
          ref: ownerRef.collection('events').doc(e.id),
          data: _eventToMap(e, actingUserId, omitMediaRef: oversizedMedia),
          merge: oversizedMedia,
        ));
      }
      for (final subcategory in snapshot.activitySubcategories) {
        if (subcategory.householdId != householdId) continue;
        writes.add((
          ref: ownerRef.collection('activitySubcategories').doc(subcategory.id),
          data: _activitySubcategoryToMap(subcategory, actingUserId),
          merge: false,
        ));
      }
      for (final r in snapshot.reminders) {
        if (r.householdId != householdId || !sharedPetIds.contains(r.petId)) {
          continue;
        }
        writes.add((
          ref: ownerRef.collection('reminders').doc(r.id),
          data: _reminderToMap(r, actingUserId),
          merge: false,
        ));
      }
      if (writes.isEmpty) return;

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
    } catch (e) {
      debugPrint('Firestore shared household push failed ($ownerUserId/$householdId): $e');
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
      final writes =
          <
            ({
              DocumentReference<Map<String, dynamic>> ref,
              Map<String, dynamic> data,
              bool merge,
            })
          >[];

      final ownedHouseholds = snapshot.households
          .where((h) => includeAllOwners || h.createdBy == userId)
          .toList();
      final ownedHouseholdIds = {for (final h in ownedHouseholds) h.id};
      final ownedPets = snapshot.pets
          .where((p) => ownedHouseholdIds.contains(p.householdId))
          .toList();
      final ownedPetIds = {for (final p in ownedPets) p.id};

      for (final h in ownedHouseholds) {
        writes.add((
          ref: userRef.collection('households').doc(h.id),
          data: _householdToMap(h, userId),
          merge: true,
        ));
      }
      for (final p in ownedPets) {
        final oversizedPhoto = _isOversizedInlineMedia(p.photoRef);
        writes.add((
          ref: userRef.collection('pets').doc(p.id),
          data: _petToMap(p, userId, omitPhotoRef: oversizedPhoto),
          merge: oversizedPhoto,
        ));
      }
      for (final e in snapshot.events) {
        if (!ownedHouseholdIds.contains(e.householdId) ||
            !ownedPetIds.contains(e.petId)) {
          continue;
        }
        final oversizedMedia = _isOversizedInlineMedia(e.mediaRef);
        writes.add((
          ref: userRef.collection('events').doc(e.id),
          data: _eventToMap(e, userId, omitMediaRef: oversizedMedia),
          merge: oversizedMedia,
        ));
      }
      for (final subcategory in snapshot.activitySubcategories) {
        if (!ownedHouseholdIds.contains(subcategory.householdId)) continue;
        writes.add((
          ref: userRef.collection('activitySubcategories').doc(subcategory.id),
          data: _activitySubcategoryToMap(subcategory, userId),
          merge: false,
        ));
      }
      for (final r in snapshot.reminders) {
        if (!ownedHouseholdIds.contains(r.householdId) ||
            !ownedPetIds.contains(r.petId)) {
          continue;
        }
        writes.add((
          ref: userRef.collection('reminders').doc(r.id),
          data: _reminderToMap(r, userId),
          merge: false,
        ));
      }
      if (writes.isEmpty) {
        if (throwOnError) {
          await fs.waitForPendingWrites().timeout(const Duration(seconds: 10));
        }
        return;
      }
      if (includeAllOwners) {
        // Records created under another account must carry this account as
        // creator, or the security rules reject them (createdBy must be this
        // user's uid).
        for (final w in writes) {
          if (w.data.containsKey('createdBy')) w.data['createdBy'] = userId;
        }
        await _writeEachReportingFailures(writes);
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
    } catch (e) {
      debugPrint('Firestore push failed for $userId: $e');
      if (throwOnError || rethrowErrors) rethrow;
    }
  }

  /// Manual backup path: writes each document on its own so one rejected
  /// document (for example by security rules) cannot sink a whole batch, and
  /// reports exactly which documents failed.
  static Future<void> _writeEachReportingFailures(
    List<
      ({
        DocumentReference<Map<String, dynamic>> ref,
        Map<String, dynamic> data,
        bool merge,
      })
    >
    writes,
  ) async {
    final failures = <String>[];
    for (var i = 0; i < writes.length; i += 10) {
      await Future.wait(
        writes.skip(i).take(10).map((w) async {
          try {
            final future = w.merge
                ? w.ref.set(w.data, SetOptions(merge: true))
                : w.ref.set(w.data);
            await future.timeout(const Duration(seconds: 15));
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
    return ref != null &&
        ref.startsWith('data:') &&
        ref.length > _maxInlineMediaChars;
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
  final ValueNotifier<SyncStatus> status =
      ValueNotifier<SyncStatus>(const SyncStatus());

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
  final Map<String, String> _sharedHouseholds = <String, String>{};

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
      final remote = await cloudAdapter.pullHouseholdSnapshot(
        ownerUserId: entry.value,
        householdId: entry.key,
      );
      if (_disposed || epoch != _userEpoch) return;
      if (remote == null) continue;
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
      await _pushOnce(userId, throwOnError: true).timeout(
        const Duration(seconds: 3),
      );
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
    _debounceTimer = Timer(const Duration(milliseconds: 600), () {
      if (!_disposed && _activeUserId == userId) {
        unawaited(_pushOnly(userId));
      }
    });
  }

  bool _pushInFlight = false;
  bool _pushDirty = false;
  Future<void>? _inFlightPush;

  Future<void> _pushOnce(
    String userId, {
    bool throwOnError = false,
    bool surfaceErrors = false,
    bool includeAllOwners = false,
  }) async {
    await _ensureRemoteAuth(userId);
    final allOwners = includeAllOwners || _pushAllOwnersFor == userId;
    final snapshot = allOwners
        ? await _db.getAllLocalRecords()
        : await _db.getAllRecordsForUser(userId);
    final adapter = _adapter;
    if (!snapshot.isEmpty || throwOnError) {
      if (adapter is CloudFirestoreSyncAdapter) {
        await adapter.pushUserSnapshot(
          userId,
          snapshot,
          throwOnError: throwOnError,
          rethrowErrors: surfaceErrors,
          includeAllOwners: allOwners,
        );
      } else if (!snapshot.isEmpty) {
        await adapter.pushUserSnapshot(userId, snapshot);
      }
    }

    if (adapter is CloudFirestoreSyncAdapter && _sharedHouseholds.isNotEmpty) {
      for (final entry in Map<String, String>.from(_sharedHouseholds).entries) {
        final sharedSnapshot = await _db.getRecordsForHousehold(entry.key);
        if (sharedSnapshot.pets.isEmpty &&
            sharedSnapshot.events.isEmpty &&
            sharedSnapshot.reminders.isEmpty &&
            sharedSnapshot.activitySubcategories.isEmpty) {
          continue;
        }
        await adapter.pushHouseholdSnapshot(
          ownerUserId: entry.value,
          householdId: entry.key,
          actingUserId: userId,
          snapshot: sharedSnapshot,
          throwOnError: throwOnError,
          rethrowErrors: surfaceErrors,
        );
      }
    }
  }

  /// After a manual backup, pushes for this user include every local record
  /// (any `createdBy`) until the user changes.
  String? _pushAllOwnersFor;

  /// Manual "back up now": pushes EVERY local record to this user's cloud
  /// space regardless of `createdBy`, waits for the server, and updates
  /// [status]. Returns `false` if it could not complete.
  Future<bool> backupNow() async {
    final userId = _activeUserId;
    if (_disposed || userId == null || userId.isEmpty) return false;
    if (!_initialPullDone || _initialPullUserId != userId) return false;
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
      _pushAllOwnersFor = userId;
      await _pushOnce(
        userId,
        throwOnError: true,
        surfaceErrors: true,
        includeAllOwners: true,
      ).timeout(const Duration(seconds: 120));
      await _onPushSuccess(userId, epoch);
      return true;
    } catch (e) {
      _pushAllOwnersFor = null;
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
    int? unsyncablePets,
  }) {
    if (_disposed || epoch != _userEpoch) return;
    status.value = status.value.copyWith(
      phase: phase,
      lastSyncedAt: lastSyncedAt,
      lastError: lastError,
      clearError: clearError,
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
      final stray = _pushAllOwnersFor == userId
          ? const <Pet>[]
          : await _db.getUnsyncablePets(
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
  /// follow-up push.
  Future<void> _pushOnly(String userId) async {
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
        final remote = await _adapter.pullUserSnapshot(userId);
        if (_disposed ||
            epoch != _userEpoch ||
            (_activeUserId != null && _activeUserId != userId)) {
          return;
        }
        if (remote != null) {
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
          hasRemoteHouseholds = remote.households.isNotEmpty;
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
      await _pushOnly(userId);
      if (_sharedHouseholds.isNotEmpty) {
        await registerAndPullSharedHouseholds(
          Map<String, String>.from(_sharedHouseholds),
        );
      }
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
  ref.onDispose(coordinator.dispose);

  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  coordinator.setActiveUser(userId);
  return coordinator;
});
