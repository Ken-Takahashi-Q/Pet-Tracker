import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/auth_provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/notifications/notification_service.dart';
import '../../core/theme/theme_provider.dart';
import '../../domain/household_sharing.dart';
import '../local/app_database.dart';
import '../local/database_providers.dart';

/// Persists household invite codes, member rosters (max 4), and join requests
/// in local `SharedPreferences` while best-effort mirroring to Cloud Firestore
/// under `/householdInvites/{inviteCode}`.
class HouseholdInviteRepository {
  HouseholdInviteRepository({
    this._firestore,
    this._random,
  });

  final FirebaseFirestore? _firestore;
  final Random? _random;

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
  }) async {
    final records = await loadAll();
    var existing = records[householdId];
    final now = DateTime.now();

    if (existing == null) {
      final code = _uniqueCode(records.values.map((r) => r.inviteCode));
      final effectiveName =
          ownerName.trim().isEmpty ? 'Owner' : ownerName.trim();
      existing = HouseholdShareRecord(
        householdId: householdId,
        householdName:
            householdName.trim().isEmpty ? 'My household' : householdName.trim(),
        ownerUserId: ownerUserId,
        inviteCode: code,
        members: [
          HouseholdMember(
            userId: ownerUserId,
            displayName: effectiveName,
            email: ownerEmail,
            role: 'owner',
            joinedAt: now,
          ),
        ],
        requests: const [],
      );
      records[householdId] = existing;
      await _saveAll(records);
      await _mirrorInviteDocToRemote(existing, createdAt: now);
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
    if (!nextMembers.any((m) => m.userId == ownerUserId)) {
      nextMembers.insert(
        0,
        HouseholdMember(
          userId: ownerUserId,
          displayName: ownerName.trim().isEmpty ? 'Owner' : ownerName.trim(),
          email: ownerEmail,
          role: 'owner',
          joinedAt: now,
        ),
      );
      if (nextMembers.length > maxHouseholdMembers) {
        nextMembers = nextMembers.take(maxHouseholdMembers).toList();
      }
      changed = true;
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
      for (final req in current.requests)
        req.copyWith(householdName: trimmed),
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
      return const HouseholdActionResult.failure(
        HouseholdInviteError.homeFull,
      );
    }

    final requesterHomes = await homesForUser(requesterUserId);
    if (requesterHomes.length >= maxHomesPerUser) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.userHomeLimitReached,
      );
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
      requesterName:
          requesterName.trim().isEmpty ? 'Member' : requesterName.trim(),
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
  }) async {
    final records = await loadAll();
    final target = records[householdId];
    if (target == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    if (target.ownerUserId != actingUserId) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.notOwner,
      );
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
      final alreadyMember =
          nextMembers.any((m) => m.userId == req.requesterUserId);
      if (!alreadyMember) {
        if (nextMembers.length >= maxHouseholdMembers) {
          return const HouseholdActionResult.failure(
            HouseholdInviteError.homeFull,
          );
        }
        final requesterHomes = await homesForUser(req.requesterUserId);
        if (requesterHomes.length >= maxHomesPerUser) {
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
      return const HouseholdActionResult.failure(
        HouseholdInviteError.notOwner,
      );
    }
    if (memberUserId == target.ownerUserId) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.notOwner,
      );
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
        if (r.ownerUserId == userId ||
            r.members.any((m) => m.userId == userId))
          r,
    ];
    return result;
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
      return const HouseholdActionResult.failure(
        HouseholdInviteError.notOwner,
      );
    }
    final nextMembers =
        target.members.where((m) => m.userId != userId).toList();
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
      return const HouseholdActionResult.failure(
        HouseholdInviteError.notOwner,
      );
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
          if (item is Map<String, dynamic>) HouseholdNotification.fromJson(item),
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

  Future<List<HouseholdNotification>> notificationsForUser(String userId) async {
    final all = await loadAllNotifications();
    final filtered =
        all.where((n) => n.recipientUserId == userId).toList()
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

  Future<void> _mirrorInviteDocToRemote(
    HouseholdShareRecord record, {
    DateTime? createdAt,
  }) async {
    final fs = _resolveFirestore();
    if (fs == null) return;
    try {
      final docRef = fs.collection('householdInvites').doc(record.inviteCode);
      final now = Timestamp.now();
      await docRef.set(
        {
          'inviteCode': record.inviteCode,
          'householdId': record.householdId,
          'householdName': record.householdName,
          'ownerUserId': record.ownerUserId,
          'memberIds': [for (final m in record.members) m.userId],
          if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt),
          'updatedAt': now,
        },
        SetOptions(merge: createdAt == null),
      );
    } catch (e) {
      debugPrint('Remote invite doc mirror skipped: $e');
    }
  }

  Future<void> _deleteInviteDocRemote(String inviteCode) async {
    final fs = _resolveFirestore();
    if (fs == null || inviteCode.isEmpty) return;
    try {
      await fs.collection('householdInvites').doc(inviteCode).delete();
    } catch (e) {
      debugPrint('Remote invite doc delete skipped: $e');
    }
  }

  Future<HouseholdShareRecord?> _fetchRemoteInviteByCode(String code) async {
    final fs = _resolveFirestore();
    if (fs == null) return null;
    try {
      final snap = await fs.collection('householdInvites').doc(code).get();
      if (!snap.exists || snap.data() == null) return null;
      final data = snap.data()!;
      final memberIds = (data['memberIds'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList();
      final ownerId = data['ownerUserId'] as String? ?? '';
      return HouseholdShareRecord(
        householdId: data['householdId'] as String? ?? code,
        householdName: data['householdName'] as String? ?? 'My household',
        ownerUserId: ownerId,
        inviteCode: code,
        members: [
          for (final id in memberIds)
            HouseholdMember(
              userId: id,
              displayName: id == ownerId ? 'Owner' : 'Member',
              role: id == ownerId ? 'owner' : 'member',
              joinedAt: DateTime.now(),
            ),
        ],
        requests: const [],
      );
    } catch (e) {
      debugPrint('Remote invite lookup failed: $e');
      return null;
    }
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
      var changed = false;
      for (final doc in snap.docs) {
        final data = doc.data();
        final requesterId =
            data['requesterUserId'] as String? ?? doc.id;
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
            householdId:
                data['householdId'] as String? ?? current.householdId,
            householdName:
                data['householdName'] as String? ?? current.householdName,
            inviteCode: current.inviteCode,
            requesterUserId: requesterId,
            requesterName: data['requesterName'] as String? ?? 'Member',
            requesterEmail: data['requesterEmail'] as String?,
            status: status,
            createdAt: createdAt,
          );
          changed = true;
        }
      }
      if (!changed) return current;
      final updated = current.copyWith(requests: byRequester.values.toList());
      records[current.householdId] = updated;
      await _saveAll(records);
      for (final doc in snap.docs) {
        final data = doc.data();
        final reqId = data['id'] as String? ?? doc.id;
        final statusName = data['status'] as String? ?? 'pending';
        if (statusName == JoinRequestStatus.pending.name) {
          final requesterId =
              data['requesterUserId'] as String? ?? doc.id;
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

final householdInviteRepositoryProvider =
    Provider<HouseholdInviteRepository>((ref) {
  return HouseholdInviteRepository();
});

class HouseholdSharingState {
  const HouseholdSharingState({
    this.isLoading = true,
    this.activeRecord,
    this.userHomes = const [],
    this.sentRequests = const [],
    this.notifications = const [],
  });

  final bool isLoading;
  final HouseholdShareRecord? activeRecord;
  final List<HouseholdShareRecord> userHomes;
  final List<HouseholdJoinRequest> sentRequests;
  final List<HouseholdNotification> notifications;

  int get unreadNotificationCount =>
      notifications.where((n) => !n.isRead).length;
}

class HouseholdShareController extends StateNotifier<HouseholdSharingState> {
  HouseholdShareController(this._ref)
      : super(const HouseholdSharingState()) {
    refresh();
  }

  final Ref _ref;
  final Set<String> _dispatchedOsNotificationIds = <String>{};

  HouseholdInviteRepository get _repo =>
      _ref.read(householdInviteRepositoryProvider);

  Future<void> refresh() async {
    try {
      final db = _ref.read(appDatabaseProvider);
      final user = _ref.read(authProvider).user;
      if (user == null) {
        if (mounted) {
          state = const HouseholdSharingState(isLoading: false);
        }
        return;
      }

      final selectedId = _ref.read(selectedHouseholdIdProvider);
      Household? household;
      if (selectedId != null && selectedId.isNotEmpty) {
        household = await db.getHousehold(selectedId);
      }
      if (household == null) {
        final fallbackId =
            await db.ensureLocalHousehold(ownerUserId: user.id);
        household = await db.getHousehold(fallbackId);
      }
      if (household == null) {
        if (mounted) {
          state = const HouseholdSharingState(isLoading: false);
        }
        return;
      }

      final allRecords = await _repo.loadAll();
      final existingRecord = allRecords[household.id];
      late final HouseholdShareRecord record;
      if (existingRecord == null || household.createdBy == user.id) {
        final ownerId = existingRecord?.ownerUserId ?? household.createdBy ?? user.id;
        final trimmedDisplay = user.displayName.trim();
        final ownerName =
            trimmedDisplay.isNotEmpty ? trimmedDisplay : user.email;
        record = await _repo.ensureHouseholdShare(
          householdId: household.id,
          householdName: household.name,
          ownerUserId: ownerId,
          ownerName: ownerName,
          ownerEmail: user.email,
        );
      } else {
        record = existingRecord;
      }

      final userHomes = await _repo.homesForUser(user.id);
      final sent = await _repo.sentRequestsForUser(user.id);
      final notifications = await _repo.notificationsForUser(user.id);
      if (mounted) {
        state = HouseholdSharingState(
          isLoading: false,
          activeRecord: record,
          userHomes: userHomes,
          sentRequests: sent,
          notifications: notifications,
        );
      }
      await _dispatchOsNotifications(notifications);
    } catch (_) {
      if (mounted) {
        state = const HouseholdSharingState(isLoading: false);
      }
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
        HouseholdNotificationType.joinRequestReceived =>
          s.notifJoinRequestBody(n.actorName, homeLabel),
        HouseholdNotificationType.joinRequestAccepted =>
          s.notifJoinAcceptedBody(homeLabel),
      };
      try {
        await _ref.read(notificationServiceProvider).showInstantNotification(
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
    final household = _ref.read(activeHouseholdStreamProvider).valueOrNull ??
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
      return const HouseholdActionResult.failure(
        HouseholdInviteError.notOwner,
      );
    }
    final trimmedDisplay = user.displayName.trim();
    final requesterName =
        trimmedDisplay.isNotEmpty ? trimmedDisplay : user.email;
    final result = await _repo.sendJoinRequest(
      rawCode: rawCode,
      requesterUserId: user.id,
      requesterName: requesterName,
      requesterEmail: user.email,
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
    if (user == null) return;
    final homes = await _repo.homesForUser(user.id);
    final chosen = homes.where((h) => h.householdId == householdId).firstOrNull;
    if (chosen == null) return;

    final db = _ref.read(appDatabaseProvider);
    await db.ensureHouseholdRow(
      id: chosen.householdId,
      name: chosen.householdName,
      createdBy: chosen.ownerUserId,
    );
    await _ref
        .read(selectedHouseholdIdProvider.notifier)
        .selectHousehold(chosen.householdId);
    await refresh();
  }

  Future<HouseholdActionResult> leaveActiveHome() async {
    final record = state.activeRecord;
    final user = _ref.read(authProvider).user;
    if (record == null || user == null) {
      return const HouseholdActionResult.failure(
        HouseholdInviteError.codeNotFound,
      );
    }
    final result = await _repo.leaveHousehold(
      householdId: record.householdId,
      userId: user.id,
    );
    if (result.ok) {
      final remaining = await _repo.homesForUser(user.id);
      await _fallbackToRemainingHome(remaining);
    }
    await refresh();
    return result;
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
    await _ref.read(appDatabaseProvider).ensureHouseholdRow(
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
  ref.listen<AsyncValue<String>>(
    localHouseholdIdProvider,
    (_, _) => controller.refresh(),
  );
  ref.listen<String?>(
    authProvider.select((s) => s.user?.id),
    (_, _) => controller.refresh(),
  );
  return controller;
});
