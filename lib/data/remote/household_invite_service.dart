import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/auth_provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/notifications/notification_service.dart';
import '../../core/theme/theme_provider.dart';
import '../../domain/household_sharing.dart';
import '../local/app_database.dart';
import '../local/database_providers.dart';
import 'firestore_sync_service.dart';

typedef RemoteMemberHomesFetcher = Future<List<HouseholdShareRecord>?> Function(
  String userId,
);

/// Persists household invite codes, member rosters (max 4), and join requests
/// in local `SharedPreferences` while best-effort mirroring to Cloud Firestore
/// under `/householdInvites/{inviteCode}`.
class HouseholdInviteRepository {
  HouseholdInviteRepository({
    this._firestore,
    this._random,
    this._remoteMemberHomesFetcher,
  });

  final FirebaseFirestore? _firestore;
  final Random? _random;
  final RemoteMemberHomesFetcher? _remoteMemberHomesFetcher;

  static const String _prefsKey = 'household_sharing_v1';
  static const String _notificationsPrefsKey = 'household_notifications_v1';
  static const Uuid _uuid = Uuid();

  FirebaseFirestore? _resolveFirestore() {
    if (Firebase.apps.isEmpty) return null;
    if (FirebaseAuth.instance.currentUser == null) return null;
    return _firestore ?? FirebaseFirestore.instance;
  }

  Future<Map<String, HouseholdShareRecord>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return <String, HouseholdShareRecord>{};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final map = <String, HouseholdShareRecord>{};
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is Map<String, dynamic>) {
          final record = HouseholdShareRecord.fromJson(value);
          if (record.householdId.isNotEmpty) {
            map[record.householdId] = record;
          }
        }
      }
      return map;
    } catch (_) {
      return <String, HouseholdShareRecord>{};
    }
  }

  Future<void> _saveAll(Map<String, HouseholdShareRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode({
      for (final entry in records.entries) entry.key: entry.value.toJson(),
    });
    await prefs.setString(_prefsKey, encoded);
  }

  /// Removes locally cached household share records and notifications.
  Future<void> clearLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    await prefs.remove(_notificationsPrefsKey);
  }

  String _uniqueCode(Iterable<String> existingCodes) {
    final used = existingCodes.map(normalizeInviteCode).toSet();
    for (var i = 0; i < 32; i++) {
      final candidate = generateInviteCode(_random);
      if (!used.contains(candidate)) return candidate;
    }
    return generateInviteCode(_random);
  }

  Future<HouseholdShareRecord> ensureHouseholdShare({
    required String householdId,
    required String householdName,
    required String ownerUserId,
    required String ownerName,
    String? ownerEmail,
    DateTime? createdAt,
  }) async {
    final records = await loadAll();
    var existing = records[householdId];
    final now = DateTime.now();

    if (existing == null) {
      final code = _uniqueCode(records.values.map((r) => r.inviteCode));
      final effectiveName = ownerName.trim().isEmpty
          ? 'Owner'
          : ownerName.trim();
      final effectiveCreatedAt = createdAt ?? now;
      existing = HouseholdShareRecord(
        householdId: householdId,
        householdName: householdName.trim().isEmpty
            ? 'My household'
            : householdName.trim(),
        ownerUserId: ownerUserId,
        inviteCode: code,
        members: [
          HouseholdMember(
            userId: ownerUserId,
            displayName: effectiveName,
            email: ownerEmail,
            role: 'owner',
            joinedAt: effectiveCreatedAt,
          ),
        ],
        requests: const [],
      );
      records[householdId] = existing;
      await _saveAll(records);
      await _mirrorInviteDocToRemote(existing, createdAt: effectiveCreatedAt);
      return existing;
    }

    var changed = false;
    var nextName = existing.householdName;
    if (householdName.trim().isNotEmpty &&
        householdName.trim() != existing.householdName) {
      nextName = householdName.trim();
      changed = true;
    }

    var nextMembers = List<HouseholdMember>.from(existing.members);
    final trimmedOwnerName = ownerName.trim();
    final ownerIdx = nextMembers.indexWhere((m) => m.userId == ownerUserId);
    if (ownerIdx < 0) {
      nextMembers.insert(
        0,
        HouseholdMember(
          userId: ownerUserId,
          displayName: trimmedOwnerName.isEmpty ? 'Owner' : trimmedOwnerName,
          email: ownerEmail,
          role: 'owner',
          joinedAt: createdAt ?? now,
        ),
      );
      if (nextMembers.length > maxHouseholdMembers) {
        nextMembers = nextMembers.take(maxHouseholdMembers).toList();
      }
      changed = true;
    } else {
      final currentOwner = nextMembers[ownerIdx];
      final nextOwnerName = !isPlaceholderMemberName(trimmedOwnerName)
          ? trimmedOwnerName
          : currentOwner.displayName;
      final nextOwnerEmail =
          !isPlaceholderMemberName(trimmedOwnerName) &&
              ownerEmail != null &&
              ownerEmail.trim().isNotEmpty
          ? ownerEmail.trim()
          : currentOwner.email;
      final nextJoinedAt =
          (createdAt != null && currentOwner.joinedAt.isAfter(createdAt))
          ? createdAt
          : currentOwner.joinedAt;
      if (nextOwnerName != currentOwner.displayName ||
          nextOwnerEmail != currentOwner.email ||
          nextJoinedAt != currentOwner.joinedAt) {
        nextMembers[ownerIdx] = HouseholdMember(
          userId: currentOwner.userId,
          displayName: nextOwnerName,
          email: nextOwnerEmail,
          role: currentOwner.role,
          joinedAt: nextJoinedAt,
        );
        changed = true;
      }
    }

    if (changed) {
      existing = existing.copyWith(
        householdName: nextName,
        members: nextMembers,
      );
      records[householdId] = existing;
      await _saveAll(records);
      await _mirrorInviteDocToRemote(existing);
    }

    final merged = await _pullRemoteRequestsIfAvailable(records, existing);
    return merged;
  }

  Future<void> updateHouseholdName(String householdId, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final records = await loadAll();
    final current = records[householdId];
    if (current == null) return;

    final updatedRequests = [
      for (final req in current.requests) req.copyWith(householdName: trimmed),
    ];
    final updated = current.copyWith(
      householdName: trimmed,
      requests: updatedRequests,
    );
    records[householdId] = updated;
    await _saveAll(records);
    final notifications = await loadAllNotifications();
    var notificationsChanged = false;
    final nextNotifications = [
      for (final n in notifications)
        if (n.householdId == householdId && n.householdName != trimmed)
          (() {
            notificationsChanged = true;
            return n.copyWith(householdName: trimmed);
          })()
        else
          n,
    ];
    if (notificationsChanged) {
      await _saveNotifications(nextNotifications);
    }
    await _mirrorInviteDocToRemote(updated);
  }

  Future<HouseholdShareRecord?> regenerateInviteCode(
    String householdId, {
    required String actingUserId,
  }) async {
    final records = await loadAll();
    final current = records[householdId];
    if (current == null) return null;
    if (current.ownerUserId != actingUserId) return null;

    final oldCode = current.inviteCode;
    final newCode = _uniqueCode([
      for (final r in records.values) r.inviteCode,
      oldCode,
    ]);
    final updated = current.copyWith(inviteCode: newCode);
    records[householdId] = updated;
    await _saveAll(records);
    await _deleteInviteDocRemote(oldCode);
    await _mirrorInviteDocToRemote(updated);
    return updated;
  }

  Future<HouseholdActionResult> sendJoinRequest({
    required String rawCode,
    required String requesterUserId,
    required String requesterName,
    String? requesterEmail,
    bool ignoreUserHomeLimit = false,
    int? maxHomesAllowed,
  }) async {
    final code = normalizeInviteCode(rawCode);
    if (!isValidInviteCode(code)) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.invalidCode,
      );
    }

    final records = await loadAll();
    var target = records.values
        .where((r) => normalizeInviteCode(r.inviteCode) == code)
        .firstOrNull;

    if (target == null) {
      target = await _fetchRemoteInviteByCode(code);
      if (target != null) {
        records[target.householdId] = target;
      }
    }

    if (target == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }

    if (target.ownerUserId == requesterUserId ||
        target.members.any((m) => m.userId == requesterUserId)) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.alreadyMember,
      );
    }

    if (target.isFull) {
      return const HouseholdActionResult.failure(HouseholdInviteError.homeFull);
    }

    if (!ignoreUserHomeLimit || maxHomesAllowed != null) {
      final requesterHomes = await homesForUser(requesterUserId);
      if (requesterHomes.length >= (maxHomesAllowed ?? maxHomesPerUser)) {
        return const HouseholdActionResult.failure(
          HouseholdInviteError.userHomeLimitReached,
        );
      }
    }

    final alreadyPending = target.requests.any(
      (r) =>
          r.requesterUserId == requesterUserId &&
          r.status == JoinRequestStatus.pending,
    );
    if (alreadyPending) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.alreadyRequested,
      );
    }

    final now = DateTime.now();
    final request = HouseholdJoinRequest(
      id: _uuid.v4(),
      householdId: target.householdId,
      householdName: target.householdName,
      inviteCode: code,
      requesterUserId: requesterUserId,
      requesterName: requesterName.trim().isEmpty
          ? 'Member'
          : requesterName.trim(),
      requesterEmail: requesterEmail,
      status: JoinRequestStatus.pending,
      createdAt: now,
    );

    final nextRequests = List<HouseholdJoinRequest>.from(target.requests)
      ..removeWhere((r) => r.requesterUserId == requesterUserId)
      ..add(request);
    final updated = target.copyWith(requests: nextRequests);
    records[target.householdId] = updated;
    await _saveAll(records);
    await _appendNotification(
      HouseholdNotification(
        id: _uuid.v4(),
        recipientUserId: target.ownerUserId,
        type: HouseholdNotificationType.joinRequestReceived,
        householdId: target.householdId,
        householdName: target.householdName,
        actorName: request.requesterName,
        requestId: request.id,
        createdAt: now,
      ),
    );
    await _mirrorJoinRequestToRemote(request);
    return HouseholdActionResult.success(request: request);
  }

  Future<HouseholdActionResult> respondToRequest({
    required String householdId,
    required String requestId,
    required String actingUserId,
    required bool accept,
    int maxHomesAllowed = maxHomesPerUser,
  }) async {
    final records = await loadAll();
    final target = records[householdId];
    if (target == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    if (target.ownerUserId != actingUserId) {
      return const HouseholdActionResult.failure(HouseholdInviteError.notOwner);
    }

    final reqIndex = target.requests.indexWhere((r) => r.id == requestId);
    if (reqIndex < 0) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    final req = target.requests[reqIndex];

    final nextMembers = List<HouseholdMember>.from(target.members);
    if (accept) {
      final alreadyMember = nextMembers.any(
        (m) => m.userId == req.requesterUserId,
      );
      if (!alreadyMember) {
        if (nextMembers.length >= maxHouseholdMembers) {
          return const HouseholdActionResult.failure(
            HouseholdInviteError.homeFull,
          );
        }
        final requesterHomes = await homesForUser(req.requesterUserId);
        if (requesterHomes.length >= maxHomesAllowed) {
          return const HouseholdActionResult.failure(
            HouseholdInviteError.userHomeLimitReached,
          );
        }
        nextMembers.add(
          HouseholdMember(
            userId: req.requesterUserId,
            displayName: req.requesterName,
            email: req.requesterEmail,
            role: 'member',
            joinedAt: DateTime.now(),
          ),
        );
      }
    }

    final updatedReq = req.copyWith(
      status: accept ? JoinRequestStatus.accepted : JoinRequestStatus.declined,
      respondedAt: DateTime.now(),
    );
    final nextRequests = List<HouseholdJoinRequest>.from(target.requests);
    nextRequests[reqIndex] = updatedReq;

    final updated = target.copyWith(
      members: nextMembers,
      requests: nextRequests,
    );
    records[householdId] = updated;
    await _saveAll(records);
    await _markRequestNotificationsRead(req.id);
    if (accept) {
      final ownerMember = target.members
          .where((m) => m.userId == target.ownerUserId)
          .firstOrNull;
      final ownerName = (ownerMember?.displayName.trim().isNotEmpty ?? false)
          ? ownerMember!.displayName
          : 'Owner';
      await _appendNotification(
        HouseholdNotification(
          id: _uuid.v4(),
          recipientUserId: req.requesterUserId,
          type: HouseholdNotificationType.joinRequestAccepted,
          householdId: target.householdId,
          householdName: target.householdName,
          actorName: ownerName,
          requestId: req.id,
          createdAt: DateTime.now(),
        ),
      );
    }
    await _mirrorInviteDocToRemote(updated);
    await _mirrorJoinRequestUpdateRemote(updatedReq);
    return HouseholdActionResult.success(request: updatedReq);
  }

  Future<HouseholdActionResult> removeMember({
    required String householdId,
    required String memberUserId,
    required String actingUserId,
  }) async {
    final records = await loadAll();
    final target = records[householdId];
    if (target == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    if (target.ownerUserId != actingUserId) {
      return const HouseholdActionResult.failure(HouseholdInviteError.notOwner);
    }
    if (memberUserId == target.ownerUserId) {
      return const HouseholdActionResult.failure(HouseholdInviteError.notOwner);
    }

    final nextMembers = target.members
        .where((m) => m.userId != memberUserId)
        .toList();
    final updated = target.copyWith(members: nextMembers);
    records[householdId] = updated;
    await _saveAll(records);
    await _mirrorInviteDocToRemote(updated);
    return const HouseholdActionResult.success();
  }

  Future<List<HouseholdShareRecord>> homesForUser(String userId) async {
    final records = await loadAll();
    final result = [
      for (final r in records.values)
        if (r.ownerUserId == userId || r.members.any((m) => m.userId == userId))
          r,
    ];
    return sortHomesForUser(result, userId);
  }

  Future<void> updateMemberDisplayName({
    required String userId,
    required String displayName,
    String? email,
  }) async {
    final trimmed = displayName.trim();
    if (userId.isEmpty || trimmed.isEmpty) return;
    final records = await loadAll();
    final updatedRecords = <HouseholdShareRecord>[];

    for (final entry in records.entries.toList()) {
      final rec = entry.value;
      var recChanged = false;
      final nextMembers = <HouseholdMember>[];
      for (final m in rec.members) {
        if (m.userId == userId) {
          final nextEmail = (email != null && email.trim().isNotEmpty)
              ? email.trim()
              : m.email;
          if (m.displayName != trimmed || m.email != nextEmail) {
            recChanged = true;
          }
          nextMembers.add(
            HouseholdMember(
              userId: m.userId,
              displayName: trimmed,
              email: nextEmail,
              role: m.role,
              joinedAt: m.joinedAt,
            ),
          );
        } else {
          nextMembers.add(m);
        }
      }
      if (recChanged) {
        final nextRec = rec.copyWith(members: nextMembers);
        records[entry.key] = nextRec;
        updatedRecords.add(nextRec);
      }
    }

    if (updatedRecords.isNotEmpty) {
      await _saveAll(records);
      for (final rec in updatedRecords) {
        if (rec.ownerUserId == userId) {
          await _mirrorInviteDocToRemote(rec);
        } else {
          await _mirrorSingleMemberNameToRemote(
            inviteCode: rec.inviteCode,
            userId: userId,
            displayName: trimmed,
          );
        }
      }
    }
  }

  Future<HouseholdActionResult> leaveHousehold({
    required String householdId,
    required String userId,
  }) async {
    final records = await loadAll();
    final target = records[householdId];
    if (target == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    if (target.ownerUserId == userId) {
      return const HouseholdActionResult.failure(HouseholdInviteError.notOwner);
    }
    final nextMembers = target.members
        .where((m) => m.userId != userId)
        .toList();
    final updated = target.copyWith(members: nextMembers);
    records[householdId] = updated;
    await _saveAll(records);
    await _mirrorInviteDocToRemote(updated);
    return const HouseholdActionResult.success();
  }

  Future<HouseholdActionResult> deleteHousehold({
    required String householdId,
    required String actingUserId,
  }) async {
    final records = await loadAll();
    final target = records[householdId];
    if (target == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    if (target.ownerUserId != actingUserId) {
      return const HouseholdActionResult.failure(HouseholdInviteError.notOwner);
    }
    records.remove(householdId);
    await _saveAll(records);

    final notifications = await loadAllNotifications();
    final remainingNotifs = [
      for (final n in notifications)
        if (n.householdId != householdId) n,
    ];
    if (remainingNotifs.length != notifications.length) {
      await _saveNotifications(remainingNotifs);
    }

    await _deleteInviteDocRemote(target.inviteCode);
    return const HouseholdActionResult.success();
  }

  Future<List<HouseholdJoinRequest>> sentRequestsForUser(String userId) async {
    final records = await loadAll();
    final result = <HouseholdJoinRequest>[];
    for (final record in records.values) {
      for (final req in record.requests) {
        if (req.requesterUserId == userId) {
          result.add(req);
        }
      }
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  Future<List<HouseholdNotification>> loadAllNotifications() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notificationsPrefsKey);
    if (raw == null || raw.isEmpty) return const <HouseholdNotification>[];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return [
        for (final item in decoded)
          if (item is Map<String, dynamic>)
            HouseholdNotification.fromJson(item),
      ];
    } catch (_) {
      return const <HouseholdNotification>[];
    }
  }

  Future<void> _saveNotifications(List<HouseholdNotification> list) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _notificationsPrefsKey,
      jsonEncode([for (final n in list) n.toJson()]),
    );
  }

  Future<void> _appendNotification(HouseholdNotification notification) async {
    final existing = await loadAllNotifications();
    final next = [notification, ...existing];
    await _saveNotifications(next);
  }

  Future<void> _markRequestNotificationsRead(String requestId) async {
    final existing = await loadAllNotifications();
    var changed = false;
    final next = [
      for (final n in existing)
        if (n.requestId == requestId &&
            n.type == HouseholdNotificationType.joinRequestReceived &&
            !n.isRead)
          (() {
            changed = true;
            return n.copyWith(isRead: true);
          })()
        else
          n,
    ];
    if (changed) {
      await _saveNotifications(next);
    }
  }

  Future<List<HouseholdNotification>> notificationsForUser(
    String userId,
  ) async {
    final all = await loadAllNotifications();
    final filtered = all.where((n) => n.recipientUserId == userId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return filtered;
  }

  Future<void> markNotificationRead(String notificationId) async {
    final all = await loadAllNotifications();
    var changed = false;
    final next = [
      for (final n in all)
        if (n.id == notificationId && !n.isRead)
          (() {
            changed = true;
            return n.copyWith(isRead: true);
          })()
        else
          n,
    ];
    if (changed) {
      await _saveNotifications(next);
    }
  }

  Future<void> markAllNotificationsRead(String userId) async {
    final all = await loadAllNotifications();
    var changed = false;
    final next = [
      for (final n in all)
        if (n.recipientUserId == userId && !n.isRead)
          (() {
            changed = true;
            return n.copyWith(isRead: true);
          })()
        else
          n,
    ];
    if (changed) {
      await _saveNotifications(next);
    }
  }

  Future<void> _mirrorSingleMemberNameToRemote({
    required String inviteCode,
    required String userId,
    required String displayName,
  }) async {
    final trimmed = displayName.trim();
    if (inviteCode.isEmpty ||
        userId.isEmpty ||
        isPlaceholderMemberName(trimmed)) {
      return;
    }
    final fs = _resolveFirestore();
    if (fs == null) return;
    try {
      final docRef = fs.collection('householdInvites').doc(inviteCode);
      await docRef.update({
        'memberNames.$userId': trimmed,
        'updatedAt': Timestamp.now(),
      });
    } catch (e) {
      debugPrint('Remote member name update skipped: $e');
    }
  }

  Future<void> _mirrorInviteDocToRemote(
    HouseholdShareRecord record, {
    DateTime? createdAt,
  }) async {
    final fs = _resolveFirestore();
    if (fs == null) return;
    try {
      final docRef = fs.collection('householdInvites').doc(record.inviteCode);
      final now = Timestamp.now();
      final memberIds = [for (final m in record.members) m.userId];
      final memberNames = <String, String>{
        for (final m in record.members)
          if (!isPlaceholderMemberName(m.displayName))
            m.userId: m.displayName.trim(),
      };
      final basePayload = <String, dynamic>{
        'inviteCode': record.inviteCode,
        'householdId': record.householdId,
        'householdName': record.householdName,
        'ownerUserId': record.ownerUserId,
        'memberIds': memberIds,
        if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt),
        'updatedAt': now,
      };
      final payloadWithNames = <String, dynamic>{
        ...basePayload,
        if (memberNames.isNotEmpty) 'memberNames': memberNames,
      };
      // Not awaited: offline, a Firestore write only completes once the
      // connection returns (the SDK queues it), and home screens must not wait.
      unawaited(
        docRef
            .set(payloadWithNames, SetOptions(merge: createdAt == null))
            .catchError((Object e) async {
              if (e is FirebaseException &&
                  e.code == 'permission-denied' &&
                  memberNames.isNotEmpty) {
                try {
                  await docRef.set(
                    basePayload,
                    SetOptions(merge: createdAt == null),
                  );
                  return;
                } catch (fallbackErr) {
                  debugPrint(
                    'Remote invite doc fallback skipped: $fallbackErr',
                  );
                }
              }
              debugPrint('Remote invite doc mirror skipped: $e');
            }),
      );

      // Also mirror memberIds onto the owner's household document so Firestore
      // rules grant invited members read/write access to pets/events/reminders.
      final currentUid = FirebaseAuth.instance.currentUser?.uid;
      if (currentUid != null && currentUid == record.ownerUserId) {
        final ownerHomeRef = fs
            .collection('users')
            .doc(record.ownerUserId)
            .collection('households')
            .doc(record.householdId);
        unawaited(
          ownerHomeRef
              .update({
                'memberIds': memberIds,
                'updatedAt': now,
                'syncedAt': FieldValue.serverTimestamp(),
              })
              .catchError((Object e) async {
                if (e is FirebaseException && e.code == 'not-found') {
                  try {
                    await ownerHomeRef.set({
                      'id': record.householdId,
                      'name': record.householdName,
                      'memberIds': memberIds,
                      'createdBy': record.ownerUserId,
                      'createdAt': createdAt != null
                          ? Timestamp.fromDate(createdAt)
                          : now,
                      'updatedAt': now,
                      'deletedAt': null,
                      'syncedAt': FieldValue.serverTimestamp(),
                    });
                  } catch (inner) {
                    debugPrint(
                      'Owner household memberIds create skipped: $inner',
                    );
                  }
                } else {
                  debugPrint('Owner household memberIds update skipped: $e');
                }
              }),
        );
      }
    } catch (e) {
      debugPrint('Remote invite doc mirror skipped: $e');
    }
  }

  Future<void> _deleteInviteDocRemote(String inviteCode) async {
    final fs = _resolveFirestore();
    if (fs == null || inviteCode.isEmpty) return;
    try {
      unawaited(
        fs.collection('householdInvites').doc(inviteCode).delete().catchError((
          Object e,
        ) {
          debugPrint('Remote invite doc delete skipped: $e');
        }),
      );
    } catch (e) {
      debugPrint('Remote invite doc delete skipped: $e');
    }
  }

  HouseholdShareRecord _shareRecordFromRemoteMap(
    String fallbackCode,
    Map<String, dynamic> data,
  ) {
    final code = normalizeInviteCode(
      data['inviteCode'] as String? ?? fallbackCode,
    );
    final memberIds = (data['memberIds'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList();
    final memberNames = <String, String>{};
    final rawMemberNames = data['memberNames'];
    if (rawMemberNames is Map) {
      for (final entry in rawMemberNames.entries) {
        final key = entry.key?.toString().trim() ?? '';
        final val = entry.value?.toString().trim() ?? '';
        if (key.isNotEmpty && val.isNotEmpty) {
          memberNames[key] = val;
        }
      }
    }
    final ownerId = data['ownerUserId'] as String? ?? '';
    final createdAtRaw = data['createdAt'];
    final docCreatedAt = createdAtRaw is Timestamp
        ? createdAtRaw.toDate()
        : (createdAtRaw is String ? DateTime.tryParse(createdAtRaw) : null);
    return HouseholdShareRecord(
      householdId: data['householdId'] as String? ?? code,
      householdName: data['householdName'] as String? ?? 'My household',
      ownerUserId: ownerId,
      inviteCode: code,
      members: [
        for (final id in memberIds)
          HouseholdMember(
            userId: id,
            displayName:
                memberNames[id] ?? (id == ownerId ? 'Owner' : 'Member'),
            role: id == ownerId ? 'owner' : 'member',
            joinedAt: id == ownerId
                ? (docCreatedAt ?? DateTime.now())
                : DateTime.now(),
          ),
      ],
      requests: const [],
    );
  }

  Future<HouseholdShareRecord?> _fetchRemoteInviteByCode(String code) async {
    final fs = _resolveFirestore();
    if (fs == null) return null;
    try {
      final snap = await fs.collection('householdInvites').doc(code).get();
      if (!snap.exists || snap.data() == null) return null;
      return _shareRecordFromRemoteMap(code, snap.data()!);
    } catch (e) {
      debugPrint('Remote invite lookup failed: $e');
      return null;
    }
  }

  Future<({List<HouseholdShareRecord> homes, bool fromCache})?>
  _fetchRemoteHomesForUser(String userId) async {
    final customFetcher = _remoteMemberHomesFetcher;
    if (customFetcher != null) {
      final homes = await customFetcher(userId);
      if (homes == null) return null;
      return (homes: homes, fromCache: false);
    }
    final fs = _resolveFirestore();
    if (fs == null) return null;
    try {
      final snap = await fs
          .collection('householdInvites')
          .where('memberIds', arrayContains: userId)
          .get()
          .timeout(const Duration(seconds: 10));
      final homes = [
        for (final doc in snap.docs)
          _shareRecordFromRemoteMap(doc.id, doc.data()),
      ];
      return (homes: homes, fromCache: snap.metadata.isFromCache);
    } catch (e) {
      debugPrint('Remote member homes pull failed: $e');
      return null;
    }
  }

  /// Pulls owned and invited households for [userId] from Firestore
  /// `/householdInvites` (where `memberIds` contains `userId`) and merges them
  /// into the local share cache.
  Future<List<HouseholdShareRecord>> syncUserHouseholdsFromRemote(
    String userId, {
    String? currentUserName,
    String? currentUserEmail,
  }) async {
    if (userId.isEmpty) return const <HouseholdShareRecord>[];
    final remoteResult = await _fetchRemoteHomesForUser(userId);
    if (remoteResult == null) {
      return homesForUser(userId);
    }

    final records = await loadAll();
    var changed = false;
    final remoteIds = <String>{};
    final trimmedUserName = currentUserName?.trim() ?? '';

    for (final remote in remoteResult.homes) {
      if (remote.householdId.isEmpty) continue;
      remoteIds.add(remote.householdId);
      final existing = records[remote.householdId];

      if (existing == null) {
        var needsNameMirror = false;
        final enrichedMembers = [
          for (final m in remote.members)
            if (m.userId == userId && !isPlaceholderMemberName(trimmedUserName))
              (() {
                if (isPlaceholderMemberName(m.displayName) ||
                    m.displayName.trim() != trimmedUserName) {
                  needsNameMirror = true;
                }
                return HouseholdMember(
                  userId: m.userId,
                  displayName: trimmedUserName,
                  email: currentUserEmail ?? m.email,
                  role: m.role,
                  joinedAt: m.joinedAt,
                );
              })()
            else
              m,
        ];
        final created = remote.copyWith(members: enrichedMembers);
        records[remote.householdId] = created;
        if (needsNameMirror) {
          if (userId == created.ownerUserId) {
            unawaited(_mirrorInviteDocToRemote(created));
          } else if (!isPlaceholderMemberName(trimmedUserName)) {
            unawaited(
              _mirrorSingleMemberNameToRemote(
                inviteCode: created.inviteCode,
                userId: userId,
                displayName: trimmedUserName,
              ),
            );
          }
        }
        changed = true;
        continue;
      }

      final existingById = {for (final m in existing.members) m.userId: m};
      final requestByUser = {
        for (final r in existing.requests) r.requesterUserId: r,
      };
      final mergedMembers = <HouseholdMember>[];
      var needsOwnerDocMirror = false;
      var needsSelfNameMirror = false;
      for (final m in remote.members) {
        final prev = existingById[m.userId];
        final req = requestByUser[m.userId];
        if (m.userId == userId && !isPlaceholderMemberName(trimmedUserName)) {
          if (isPlaceholderMemberName(m.displayName) ||
              m.displayName.trim() != trimmedUserName) {
            if (userId == remote.ownerUserId) {
              needsOwnerDocMirror = true;
            } else {
              needsSelfNameMirror = true;
            }
          }
          mergedMembers.add(
            HouseholdMember(
              userId: m.userId,
              displayName: trimmedUserName,
              email: currentUserEmail ?? prev?.email ?? m.email,
              role: m.role,
              joinedAt: prev?.joinedAt ?? m.joinedAt,
            ),
          );
        } else if (!isPlaceholderMemberName(m.displayName)) {
          mergedMembers.add(
            HouseholdMember(
              userId: m.userId,
              displayName: m.displayName.trim(),
              email: prev?.email ?? req?.requesterEmail ?? m.email,
              role: m.role,
              joinedAt: prev?.joinedAt ?? m.joinedAt,
            ),
          );
        } else if (prev != null && !isPlaceholderMemberName(prev.displayName)) {
          if (userId == remote.ownerUserId) {
            needsOwnerDocMirror = true;
          }
          mergedMembers.add(prev);
        } else if (req != null && !isPlaceholderMemberName(req.requesterName)) {
          if (userId == remote.ownerUserId) {
            needsOwnerDocMirror = true;
          }
          mergedMembers.add(
            HouseholdMember(
              userId: m.userId,
              displayName: req.requesterName.trim(),
              email: prev?.email ?? req.requesterEmail ?? m.email,
              role: m.role,
              joinedAt: prev?.joinedAt ?? m.joinedAt,
            ),
          );
        } else {
          mergedMembers.add(m);
        }
      }

      final updatedRequests = [
        for (final req in existing.requests)
          if (req.requesterUserId == userId &&
              req.status == JoinRequestStatus.pending)
            req.copyWith(
              status: JoinRequestStatus.accepted,
              respondedAt: req.respondedAt ?? DateTime.now(),
            )
          else
            req,
      ];

      final nextName = remote.householdName.trim().isNotEmpty
          ? remote.householdName
          : existing.householdName;
      final nextCode = remote.inviteCode.isNotEmpty
          ? remote.inviteCode
          : existing.inviteCode;

      final updated = existing.copyWith(
        householdName: nextName,
        inviteCode: nextCode,
        members: mergedMembers,
        requests: updatedRequests,
      );
      if (jsonEncode(updated.toJson()) != jsonEncode(existing.toJson())) {
        records[remote.householdId] = updated;
        changed = true;
      }
      if (needsOwnerDocMirror) {
        unawaited(_mirrorInviteDocToRemote(updated));
      } else if (needsSelfNameMirror &&
          !isPlaceholderMemberName(trimmedUserName)) {
        unawaited(
          _mirrorSingleMemberNameToRemote(
            inviteCode: updated.inviteCode,
            userId: userId,
            displayName: trimmedUserName,
          ),
        );
      }
    }

    // If authoritative server data says the user is no longer in a non-owned
    // home (e.g. removed by owner or deleted), drop membership locally.
    if (!remoteResult.fromCache) {
      for (final entry in records.entries.toList()) {
        final rec = entry.value;
        if (rec.ownerUserId == userId) continue;
        if (remoteIds.contains(rec.householdId)) continue;
        if (rec.members.any((m) => m.userId == userId)) {
          final remaining = rec.members
              .where((m) => m.userId != userId)
              .toList();
          records[entry.key] = rec.copyWith(members: remaining);
          changed = true;
        }
      }
    }

    if (changed) {
      await _saveAll(records);
    }
    return [
      for (final r in records.values)
        if (r.ownerUserId == userId || r.members.any((m) => m.userId == userId))
          r,
    ];
  }

  Future<void> _mirrorJoinRequestToRemote(HouseholdJoinRequest req) async {
    final fs = _resolveFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('householdInvites')
          .doc(req.inviteCode)
          .collection('requests')
          .doc(req.requesterUserId)
          .set({
            'id': req.id,
            'householdId': req.householdId,
            'householdName': req.householdName,
            'inviteCode': req.inviteCode,
            'requesterUserId': req.requesterUserId,
            'requesterName': req.requesterName,
            'requesterEmail': req.requesterEmail,
            'status': req.status.name,
            'createdAt': Timestamp.fromDate(req.createdAt),
            'respondedAt': null,
          });
    } catch (e) {
      debugPrint('Remote join request mirror skipped: $e');
    }
  }

  Future<void> _mirrorJoinRequestUpdateRemote(HouseholdJoinRequest req) async {
    final fs = _resolveFirestore();
    if (fs == null) return;
    try {
      await fs
          .collection('householdInvites')
          .doc(req.inviteCode)
          .collection('requests')
          .doc(req.requesterUserId)
          .update({
            'status': req.status.name,
            'respondedAt': req.respondedAt != null
                ? Timestamp.fromDate(req.respondedAt!)
                : Timestamp.now(),
          });
    } catch (e) {
      debugPrint('Remote join request update skipped: $e');
    }
  }

  Future<HouseholdShareRecord> _pullRemoteRequestsIfAvailable(
    Map<String, HouseholdShareRecord> records,
    HouseholdShareRecord current,
  ) async {
    final fs = _resolveFirestore();
    if (fs == null) return current;
    try {
      final snap = await fs
          .collection('householdInvites')
          .doc(current.inviteCode)
          .collection('requests')
          .get();
      if (snap.docs.isEmpty) return current;

      final byRequester = <String, HouseholdJoinRequest>{
        for (final r in current.requests) r.requesterUserId: r,
      };
      var reqChanged = false;
      for (final doc in snap.docs) {
        final data = doc.data();
        final requesterId = data['requesterUserId'] as String? ?? doc.id;
        if (!byRequester.containsKey(requesterId)) {
          final statusName = data['status'] as String? ?? 'pending';
          final status = JoinRequestStatus.values.firstWhere(
            (s) => s.name == statusName,
            orElse: () => JoinRequestStatus.pending,
          );
          final createdAtRaw = data['createdAt'];
          final createdAt = createdAtRaw is Timestamp
              ? createdAtRaw.toDate()
              : DateTime.now();
          byRequester[requesterId] = HouseholdJoinRequest(
            id: data['id'] as String? ?? doc.id,
            householdId: data['householdId'] as String? ?? current.householdId,
            householdName:
                data['householdName'] as String? ?? current.householdName,
            inviteCode: current.inviteCode,
            requesterUserId: requesterId,
            requesterName: data['requesterName'] as String? ?? 'Member',
            requesterEmail: data['requesterEmail'] as String?,
            status: status,
            createdAt: createdAt,
          );
          reqChanged = true;
        }
      }

      var memberBackfilled = false;
      final backfilledMembers = <HouseholdMember>[
        for (final m in current.members)
          (() {
            final req = byRequester[m.userId];
            if (req == null) return m;
            final needsName =
                isPlaceholderMemberName(m.displayName) &&
                !isPlaceholderMemberName(req.requesterName);
            final needsEmail =
                (m.email == null || m.email!.trim().isEmpty) &&
                (req.requesterEmail != null &&
                    req.requesterEmail!.trim().isNotEmpty);
            if (!needsName && !needsEmail) return m;
            memberBackfilled = true;
            return HouseholdMember(
              userId: m.userId,
              displayName: needsName ? req.requesterName.trim() : m.displayName,
              email: needsEmail ? req.requesterEmail!.trim() : m.email,
              role: m.role,
              joinedAt: m.joinedAt,
            );
          })(),
      ];

      if (!reqChanged && !memberBackfilled) return current;
      final updated = current.copyWith(
        members: memberBackfilled ? backfilledMembers : current.members,
        requests: reqChanged ? byRequester.values.toList() : current.requests,
      );
      records[current.householdId] = updated;
      await _saveAll(records);
      if (memberBackfilled) {
        unawaited(_mirrorInviteDocToRemote(updated));
      }
      for (final doc in snap.docs) {
        final data = doc.data();
        final reqId = data['id'] as String? ?? doc.id;
        final statusName = data['status'] as String? ?? 'pending';
        if (statusName == JoinRequestStatus.pending.name) {
          final requesterId = data['requesterUserId'] as String? ?? doc.id;
          final existingNotifs = await loadAllNotifications();
          final alreadyNotified = existingNotifs.any(
            (n) =>
                n.recipientUserId == current.ownerUserId &&
                n.requestId == reqId &&
                n.type == HouseholdNotificationType.joinRequestReceived,
          );
          if (!alreadyNotified) {
            final req = byRequester[requesterId];
            if (req != null) {
              await _appendNotification(
                HouseholdNotification(
                  id: _uuid.v4(),
                  recipientUserId: current.ownerUserId,
                  type: HouseholdNotificationType.joinRequestReceived,
                  householdId: current.householdId,
                  householdName: current.householdName,
                  actorName: req.requesterName,
                  requestId: req.id,
                  createdAt: req.createdAt,
                ),
              );
            }
          }
        }
      }
      return updated;
    } catch (e) {
      debugPrint('Remote requests pull skipped: $e');
      return current;
    }
  }
}

final householdInviteRepositoryProvider = Provider<HouseholdInviteRepository>((
  ref,
) {
  return HouseholdInviteRepository();
});

class HouseholdSharingState {
  const HouseholdSharingState({
    this.isLoading = true,
    this.switchingHouseholdId,
    this.activeRecord,
    this.userHomes = const [],
    this.sentRequests = const [],
    this.notifications = const [],
  });

  final bool isLoading;
  final String? switchingHouseholdId;
  final HouseholdShareRecord? activeRecord;
  final List<HouseholdShareRecord> userHomes;
  final List<HouseholdJoinRequest> sentRequests;
  final List<HouseholdNotification> notifications;

  bool get isSwitching => switchingHouseholdId != null;

  int get unreadNotificationCount =>
      notifications.where((n) => !n.isRead).length;

  HouseholdSharingState copyWith({
    bool? isLoading,
    String? switchingHouseholdId,
    bool clearSwitchingHouseholdId = false,
    HouseholdShareRecord? activeRecord,
    List<HouseholdShareRecord>? userHomes,
    List<HouseholdJoinRequest>? sentRequests,
    List<HouseholdNotification>? notifications,
  }) {
    return HouseholdSharingState(
      isLoading: isLoading ?? this.isLoading,
      switchingHouseholdId: clearSwitchingHouseholdId
          ? null
          : (switchingHouseholdId ?? this.switchingHouseholdId),
      activeRecord: activeRecord ?? this.activeRecord,
      userHomes: userHomes ?? this.userHomes,
      sentRequests: sentRequests ?? this.sentRequests,
      notifications: notifications ?? this.notifications,
    );
  }
}

class HouseholdShareController extends StateNotifier<HouseholdSharingState> {
  HouseholdShareController(this._ref) : super(const HouseholdSharingState()) {
    refresh();
  }

  final Ref _ref;
  final Set<String> _dispatchedOsNotificationIds = <String>{};
  int _refreshSeq = 0;
  String? _switchingHouseholdId;

  HouseholdInviteRepository get _repo =>
      _ref.read(householdInviteRepositoryProvider);

  Future<void> refresh() async {
    final seq = ++_refreshSeq;
    try {
      final db = _ref.read(appDatabaseProvider);
      final user = _ref.read(authProvider).user;
      if (user == null) {
        if (mounted && seq == _refreshSeq) {
          state = const HouseholdSharingState(isLoading: false);
        }
        return;
      }

      final trimmedDisplay = user.displayName.trim();
      final ownerName = trimmedDisplay.isNotEmpty ? trimmedDisplay : user.email;

      // Wait for localHouseholdIdProvider so we never create a duplicate empty
      // home before initial remote pull completes.
      final activeId = await _ref.read(localHouseholdIdProvider.future);
      if (!mounted || seq != _refreshSeq) return;

      // Sync both owned and invited households from /householdInvites.
      final remoteHomes = await _repo.syncUserHouseholdsFromRemote(
        user.id,
        currentUserName: ownerName,
        currentUserEmail: user.email,
      );
      if (!mounted || seq != _refreshSeq) return;
      final sharedHomeOwners = <String, String>{};
      for (final remoteHome in remoteHomes) {
        if (remoteHome.ownerUserId != user.id) {
          await db.ensureHouseholdRow(
            id: remoteHome.householdId,
            name: remoteHome.householdName,
            createdBy: remoteHome.ownerUserId,
            notify: false,
          );
          sharedHomeOwners[remoteHome.householdId] = remoteHome.ownerUserId;
        }
      }
      if (sharedHomeOwners.isNotEmpty) {
        await _ref
            .read(firestoreSyncProvider)
            .registerAndPullSharedHouseholds(sharedHomeOwners);
        if (!mounted || seq != _refreshSeq) return;
      }

      // Ensure share records exist for all locally owned households (e.g. 2 owned homes).
      final ownedLocal = await db.getOwnedHouseholds(user.id);
      final ownedCreatedAt = <String, DateTime>{
        for (final owned in ownedLocal) owned.id: owned.createdAt,
      };
      for (final owned in ownedLocal) {
        await _repo.ensureHouseholdShare(
          householdId: owned.id,
          householdName: owned.name,
          ownerUserId: user.id,
          ownerName: ownerName,
          ownerEmail: user.email,
          createdAt: owned.createdAt,
        );
      }
      if (!mounted || seq != _refreshSeq) return;

      final household = await db.getHousehold(activeId);
      if (household == null) {
        if (mounted && seq == _refreshSeq) {
          state = const HouseholdSharingState(isLoading: false);
        }
        return;
      }
      if (household.createdBy == user.id) {
        ownedCreatedAt[household.id] = household.createdAt;
      }

      final allRecords = await _repo.loadAll();
      final existingRecord = allRecords[household.id];
      late final HouseholdShareRecord record;
      if (existingRecord == null || household.createdBy == user.id) {
        final ownerId =
            existingRecord?.ownerUserId ?? household.createdBy ?? user.id;
        record = await _repo.ensureHouseholdShare(
          householdId: household.id,
          householdName: household.name,
          ownerUserId: ownerId,
          ownerName: ownerName,
          ownerEmail: user.email,
          createdAt: household.createdAt,
        );
      } else {
        record = existingRecord;
      }

      final userHomes = sortHomesForUser(
        await _repo.homesForUser(user.id),
        user.id,
        householdCreatedAt: ownedCreatedAt,
      );

      final sent = await _repo.sentRequestsForUser(user.id);
      final notifications = await _repo.notificationsForUser(user.id);
      if (mounted && seq == _refreshSeq) {
        final streamedHomeId = _ref
            .read(activeHouseholdStreamProvider)
            .valueOrNull
            ?.id;
        final targetReached =
            _switchingHouseholdId != null &&
            activeId == _switchingHouseholdId &&
            streamedHomeId == _switchingHouseholdId;
        if (targetReached) {
          _switchingHouseholdId = null;
        }
        final stillSwitching = _switchingHouseholdId;
        state = HouseholdSharingState(
          isLoading: false,
          switchingHouseholdId: stillSwitching,
          activeRecord: record,
          userHomes: userHomes,
          sentRequests: sent,
          notifications: notifications,
        );
      }
      unawaited(_syncWidgetHouseholdChoices(userHomes, activeId));
      await _dispatchOsNotifications(notifications);
    } catch (_) {
      if (mounted && seq == _refreshSeq) {
        state = const HouseholdSharingState(isLoading: false);
      }
    }
  }

  Future<void> _syncWidgetHouseholdChoices(
    List<HouseholdShareRecord> userHomes,
    String activeId,
  ) async {
    // Keep the available homes in the native widget's shared preferences so
    // its background action can cycle homes without launching the app.
    try {
      await HomeWidget.saveWidgetData<String>(
        'household_ids',
        jsonEncode(userHomes.map((home) => home.householdId).toList()),
      );
      await HomeWidget.saveWidgetData<String>(
        'household_names',
        jsonEncode(userHomes.map((home) => home.householdName).toList()),
      );
      final activeHome = userHomes
          .where((home) => home.householdId == activeId)
          .firstOrNull;
      if (activeHome != null) {
        await HomeWidget.saveWidgetData<String>(
          'household_name',
          activeHome.householdName,
        );
      }
      await HomeWidget.saveWidgetData<int>('household_count', userHomes.length);
      await HomeWidget.updateWidget(androidName: 'PetTrackerWidgetProvider');
    } catch (_) {
      // Widget preferences are best-effort; household switching in-app
      // remains available if the launcher widget is unavailable.
    }
  }

  Future<void> _dispatchOsNotifications(
    List<HouseholdNotification> notifications,
  ) async {
    if (!_ref.read(notificationsEnabledProvider)) return;
    final s = _ref.read(stringsProvider);
    for (final n in notifications) {
      if (n.isRead || !_dispatchedOsNotificationIds.add(n.id)) continue;
      final trimmedHome = n.householdName.trim();
      final homeLabel = (trimmedHome.isEmpty || trimmedHome == 'My household')
          ? s.myHousehold
          : trimmedHome;
      final title = switch (n.type) {
        HouseholdNotificationType.joinRequestReceived =>
          s.notifJoinRequestTitle,
        HouseholdNotificationType.joinRequestAccepted =>
          s.notifJoinAcceptedTitle,
      };
      final body = switch (n.type) {
        HouseholdNotificationType.joinRequestReceived => s.notifJoinRequestBody(
          n.actorName,
          homeLabel,
        ),
        HouseholdNotificationType.joinRequestAccepted =>
          s.notifJoinAcceptedBody(homeLabel),
      };
      try {
        await _ref
            .read(notificationServiceProvider)
            .showInstantNotification(
              id: n.id.hashCode & 0x7fffffff,
              title: title,
              body: body,
            );
      } catch (_) {
        // Ignore OS notification channel failures on unsupported targets.
      }
    }
  }

  Future<void> markNotificationRead(String notificationId) async {
    await _repo.markNotificationRead(notificationId);
    await refresh();
  }

  Future<void> markAllNotificationsRead() async {
    final user = _ref.read(authProvider).user;
    if (user == null) return;
    await _repo.markAllNotificationsRead(user.id);
    await refresh();
  }

  Future<void> renameHome(String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final household =
        _ref.read(activeHouseholdStreamProvider).valueOrNull ??
        await _ref.read(activeHouseholdStreamProvider.future);
    if (household == null) return;
    final AppDatabase db = _ref.read(appDatabaseProvider);
    await db.renameHousehold(household.id, trimmed);
    await _repo.updateHouseholdName(household.id, trimmed);
    await refresh();
  }

  Future<void> regenerateCode() async {
    final record = state.activeRecord;
    final user = _ref.read(authProvider).user;
    if (record == null || user == null) return;
    await _repo.regenerateInviteCode(record.householdId, actingUserId: user.id);
    await refresh();
  }

  Future<HouseholdActionResult> sendJoinRequest(String rawCode) async {
    final user = _ref.read(authProvider).user;
    if (user == null) {
      return const HouseholdActionResult.failure(HouseholdInviteError.notOwner);
    }
    final trimmedDisplay = user.displayName.trim();
    final requesterName = trimmedDisplay.isNotEmpty
        ? trimmedDisplay
        : user.email;
    final result = await _repo.sendJoinRequest(
      rawCode: rawCode,
      requesterUserId: user.id,
      requesterName: requesterName,
      requesterEmail: user.email,
      maxHomesAllowed: maxHomesPerUser,
    );
    await refresh();
    return result;
  }

  Future<HouseholdActionResult> respondToRequest({
    required String requestId,
    required bool accept,
  }) async {
    final record = state.activeRecord;
    final user = _ref.read(authProvider).user;
    if (record == null || user == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    final result = await _repo.respondToRequest(
      householdId: record.householdId,
      requestId: requestId,
      actingUserId: user.id,
      accept: accept,
      maxHomesAllowed: maxHomesPerUser,
    );
    await refresh();
    return result;
  }

  Future<HouseholdActionResult> removeMember(String memberUserId) async {
    final record = state.activeRecord;
    final user = _ref.read(authProvider).user;
    if (record == null || user == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    final result = await _repo.removeMember(
      householdId: record.householdId,
      memberUserId: memberUserId,
      actingUserId: user.id,
    );
    await refresh();
    return result;
  }

  Future<void> selectHome(String householdId) async {
    final user = _ref.read(authProvider).user;
    if (user == null || householdId.isEmpty) return;
    if (_switchingHouseholdId == householdId) return;
    _switchingHouseholdId = householdId;
    if (mounted) {
      state = state.copyWith(switchingHouseholdId: householdId);
    }
    try {
      final homes = await _repo.homesForUser(user.id);
      final chosen = homes
          .where((h) => h.householdId == householdId)
          .firstOrNull;
      if (chosen == null) return;

      final db = _ref.read(appDatabaseProvider);
      await db.ensureHouseholdRow(
        id: chosen.householdId,
        name: chosen.householdName,
        createdBy: chosen.ownerUserId,
        notify: chosen.ownerUserId == user.id,
      );
      if (chosen.ownerUserId != user.id) {
        await _ref.read(firestoreSyncProvider).registerAndPullSharedHouseholds({
          chosen.householdId: chosen.ownerUserId,
        });
      }
      await _ref
          .read(selectedHouseholdIdProvider.notifier)
          .selectHousehold(chosen.householdId);
      _ref.invalidate(localHouseholdIdProvider);
      await _ref.read(localHouseholdIdProvider.future);
      try {
        await _ref
            .read(activeHouseholdStreamProvider.future)
            .timeout(const Duration(seconds: 6));
      } catch (_) {}
      await refresh();
      final currentStreamId = _ref
          .read(activeHouseholdStreamProvider)
          .valueOrNull
          ?.id;
      if (currentStreamId == chosen.householdId) {
        _switchingHouseholdId = null;
        if (mounted && state.switchingHouseholdId != null) {
          state = state.copyWith(clearSwitchingHouseholdId: true);
        }
      }
    } catch (_) {
      _switchingHouseholdId = null;
      if (mounted && state.switchingHouseholdId != null) {
        state = state.copyWith(clearSwitchingHouseholdId: true);
      }
      rethrow;
    }
  }

  /// Creates an additional home owned by the signed-in user and makes it
  /// active. A user can own up to [maxOwnedHomesPerUser] homes; accounts
  /// can be in at most [maxHomesPerUser] homes in total (owned + joined).
  Future<HouseholdActionResult> createHome(String name) async {
    final user = _ref.read(authProvider).user;
    if (user == null) {
      return const HouseholdActionResult.failure(HouseholdInviteError.notOwner);
    }
    final homes = await _repo.homesForUser(user.id);
    const homeLimit = maxHomesPerUser;
    final owned = homes.where((h) => h.ownerUserId == user.id).length;
    if (owned >= maxOwnedHomesPerUser) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.ownedHomeLimitReached,
      );
    }
    if (homes.length >= homeLimit) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.userHomeLimitReached,
      );
    }
    final trimmed = name.trim();
    final db = _ref.read(appDatabaseProvider);
    final id = await db.createLocalHousehold(
      ownerUserId: user.id,
      name: trimmed.isEmpty ? 'My household' : trimmed,
    );

    // Switch the active household explicitly. The selected ID is persisted
    // separately from localHouseholdIdProvider, so invalidate the cached
    // FutureProvider before refreshing; otherwise refresh() can keep using
    // the previous household and make the newly created home appear to be
    // associated with the old one.
    _switchingHouseholdId = id;
    if (mounted) {
      state = state.copyWith(switchingHouseholdId: id);
    }
    try {
      await _ref.read(selectedHouseholdIdProvider.notifier).selectHousehold(id);
      _ref.invalidate(localHouseholdIdProvider);
      await _ref.read(localHouseholdIdProvider.future);

      // Wait until the active household stream reflects the new ID before
      // refreshing household-sharing state and returning to the UI.
      try {
        await _ref
            .read(activeHouseholdStreamProvider.future)
            .timeout(const Duration(seconds: 6));
      } catch (_) {}
      await refresh();
      final currentStreamId = _ref
          .read(activeHouseholdStreamProvider)
          .valueOrNull
          ?.id;
      if (currentStreamId == id) {
        _switchingHouseholdId = null;
        if (mounted && state.switchingHouseholdId != null) {
          state = state.copyWith(clearSwitchingHouseholdId: true);
        }
      }
    } catch (_) {
      _switchingHouseholdId = null;
      if (mounted && state.switchingHouseholdId != null) {
        state = state.copyWith(clearSwitchingHouseholdId: true);
      }
      rethrow;
    }
    return const HouseholdActionResult.success();
  }

  Future<void> updateCurrentUserDisplayName(String displayName) async {
    final user = _ref.read(authProvider).user;
    if (user == null) return;
    await _repo.updateMemberDisplayName(
      userId: user.id,
      displayName: displayName,
      email: user.email,
    );
    await refresh();
  }

  Future<HouseholdActionResult> leaveHome(String householdId) async {
    final user = _ref.read(authProvider).user;
    if (user == null || householdId.isEmpty) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    final result = await _repo.leaveHousehold(
      householdId: householdId,
      userId: user.id,
    );
    if (result.ok && state.activeRecord?.householdId == householdId) {
      final remaining = await _repo.homesForUser(user.id);
      await _fallbackToRemainingHome(remaining);
    }
    await refresh();
    return result;
  }

  Future<HouseholdActionResult> leaveActiveHome() async {
    final record = state.activeRecord;
    if (record == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    return leaveHome(record.householdId);
  }

  Future<HouseholdActionResult> deleteActiveHome() async {
    final record = state.activeRecord;
    final user = _ref.read(authProvider).user;
    if (record == null || user == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    final result = await _repo.deleteHousehold(
      householdId: record.householdId,
      actingUserId: user.id,
    );
    if (result.ok) {
      await _ref
          .read(appDatabaseProvider)
          .softDeleteHousehold(record.householdId);
      final remaining = await _repo.homesForUser(user.id);
      await _fallbackToRemainingHome(remaining);
    }
    await refresh();
    return result;
  }

  Future<void> _fallbackToRemainingHome(
    List<HouseholdShareRecord> remaining,
  ) async {
    final selectedNotifier = _ref.read(selectedHouseholdIdProvider.notifier);
    if (remaining.isEmpty) {
      await selectedNotifier.selectHousehold(null);
      return;
    }
    final nextHome = remaining.first;
    await _ref
        .read(appDatabaseProvider)
        .ensureHouseholdRow(
          id: nextHome.householdId,
          name: nextHome.householdName,
          createdBy: nextHome.ownerUserId,
        );
    await selectedNotifier.selectHousehold(nextHome.householdId);
  }
}

final householdShareControllerProvider =
    StateNotifierProvider<HouseholdShareController, HouseholdSharingState>((
      ref,
    ) {
      final controller = HouseholdShareController(ref);
      ref.listen<String?>(
        activeHouseholdIdProvider,
        (prev, next) {
          if (prev != next) controller.refresh();
        },
      );
      ref.listen<String?>(
        authProvider.select((s) => s.user?.id),
        (_, _) => controller.refresh(),
      );
      return controller;
    });
