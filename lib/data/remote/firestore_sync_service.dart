import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_provider.dart';
import '../local/app_database.dart';
import '../local/database_providers.dart';
import '../local/tables.dart';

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
      ]);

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

      return UserSyncSnapshot(
        households: households,
        pets: pets,
        events: events,
        reminders: reminders,
      );
    } catch (e) {
      debugPrint('Firestore pull failed for $userId: $e');
      return null;
    }
  }

  @override
  Future<void> pushUserSnapshot(
    String userId,
    UserSyncSnapshot snapshot,
  ) async {
    final fs = _resolveFirestore(userId);
    if (fs == null) return;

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

      for (final h in snapshot.households) {
        writes.add((
          ref: userRef.collection('households').doc(h.id),
          data: _householdToMap(h, userId),
          merge: false,
        ));
      }
      for (final p in snapshot.pets) {
        final oversizedPhoto = _isOversizedInlineMedia(p.photoRef);
        writes.add((
          ref: userRef.collection('pets').doc(p.id),
          data: _petToMap(p, userId, omitPhotoRef: oversizedPhoto),
          merge: oversizedPhoto,
        ));
      }
      for (final e in snapshot.events) {
        final oversizedMedia = _isOversizedInlineMedia(e.mediaRef);
        writes.add((
          ref: userRef.collection('events').doc(e.id),
          data: _eventToMap(e, userId, omitMediaRef: oversizedMedia),
          merge: oversizedMedia,
        ));
      }
      for (final r in snapshot.reminders) {
        writes.add((
          ref: userRef.collection('reminders').doc(r.id),
          data: _reminderToMap(r, userId),
          merge: false,
        ));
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
        await batch.commit();
      }
    } catch (e) {
      debugPrint('Firestore push failed for $userId: $e');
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
    'subtype': e.subtype,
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
      subtype: data['subtype'] as String?,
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
    'subtype': r.subtype,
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
      subtype: data['subtype'] as String?,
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
  }) {
    _changesSub = _db.localChanges.listen((_) => _schedulePush());
  }

  final AppDatabase _db;
  final RemoteSyncAdapter _adapter;
  final VoidCallback? onRemoteApplied;

  StreamSubscription<void>? _changesSub;
  Timer? _debounceTimer;
  String? _activeUserId;
  bool _disposed = false;
  Future<void>? _inFlightSync;

  void setActiveUser(String? userId) {
    if (_disposed) return;
    if (_activeUserId == userId) return;
    _activeUserId = userId;
    _debounceTimer?.cancel();
    if (userId != null && userId.isNotEmpty) {
      unawaited(syncForUser(userId));
    }
  }

  void _schedulePush() {
    final userId = _activeUserId;
    if (_disposed || userId == null || userId.isEmpty) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 600), () {
      if (!_disposed && _activeUserId == userId) {
        unawaited(_pushOnly(userId));
      }
    });
  }

  Future<void> _pushOnly(String userId) async {
    try {
      final snapshot = await _db.getAllRecordsForUser(userId);
      await _adapter.pushUserSnapshot(userId, snapshot);
    } catch (e) {
      debugPrint('Debounced sync push failed for $userId: $e');
    }
  }

  /// Pulls remote records for [userId] into local SQLite (in foreign-key
  /// order), then pushes all local records for [userId] back to remote.
  Future<void> syncForUser(String userId) {
    final existing = _inFlightSync;
    if (existing != null) {
      return existing.then((_) {
        if (!_disposed && _activeUserId == userId) {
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
    try {
      final remote = await _adapter.pullUserSnapshot(userId);
      if (_disposed) return;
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
        });
        if (remote.households.isNotEmpty) {
          onRemoteApplied?.call();
        }
      }
      if (_disposed) return;
      final local = await _db.getAllRecordsForUser(userId);
      await _adapter.pushUserSnapshot(userId, local);
    } catch (e) {
      debugPrint('Sync failed for $userId: $e');
    }
  }

  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _changesSub?.cancel();
  }
}

final remoteSyncAdapterProvider = Provider<RemoteSyncAdapter>((ref) {
  return CloudFirestoreSyncAdapter();
});

final firestoreSyncProvider = Provider<FirestoreSyncCoordinator>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final adapter = ref.watch(remoteSyncAdapterProvider);
  final coordinator = FirestoreSyncCoordinator(
    db: db,
    adapter: adapter,
    onRemoteApplied: () => ref.invalidate(localHouseholdIdProvider),
  );
  ref.onDispose(coordinator.dispose);

  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  coordinator.setActiveUser(userId);
  return coordinator;
});
