import 'dart:math';

/// Maximum number of members allowed in a single home (1 owner + up to 3 invited).
const int maxHouseholdMembers = 4;

/// Maximum number of homes a free user account can belong to at once.
const int maxHomesPerUser = 2;

/// Maximum number of homes a Premium user account can belong to at once.
const int maxHomesPerProUser = 4;

/// Maximum number of homes a user can own. The total home limit still applies.
const int maxOwnedHomesPerUser = maxHomesPerProUser;

/// Unambiguous uppercase letters used for 6-letter invite codes (excludes I, O).
const String _inviteAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ';

/// Uppercases and strips whitespace from a user-entered invite code.
String normalizeInviteCode(String raw) =>
    raw.replaceAll(RegExp(r'\s+'), '').toUpperCase();

/// Returns true if [raw] normalizes to exactly 6 uppercase ASCII letters.
bool isValidInviteCode(String raw) {
  final normalized = normalizeInviteCode(raw);
  return RegExp(r'^[A-Z]{6}$').hasMatch(normalized);
}

/// Generates a random 6-letter uppercase invite code from [_inviteAlphabet].
String generateInviteCode([Random? random]) {
  final rng = random ?? Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < 6; i++) {
    buffer.write(_inviteAlphabet[rng.nextInt(_inviteAlphabet.length)]);
  }
  return buffer.toString();
}

enum JoinRequestStatus { pending, accepted, declined }

enum HouseholdInviteError {
  invalidCode,
  codeNotFound,
  alreadyMember,
  alreadyRequested,
  homeFull,
  userHomeLimitReached,
  ownedHomeLimitReached,
  notOwner,
}

class HouseholdMember {
  const HouseholdMember({
    required this.userId,
    required this.displayName,
    this.email,
    required this.role,
    required this.joinedAt,
  });

  final String userId;
  final String displayName;
  final String? email;
  final String role; // 'owner' | 'member'
  final DateTime joinedAt;

  bool get isOwner => role == 'owner';

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'displayName': displayName,
        'email': email,
        'role': role,
        'joinedAt': joinedAt.toIso8601String(),
      };

  factory HouseholdMember.fromJson(Map<String, dynamic> json) {
    return HouseholdMember(
      userId: json['userId'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      email: json['email'] as String?,
      role: json['role'] as String? ?? 'member',
      joinedAt: DateTime.tryParse(json['joinedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class HouseholdJoinRequest {
  const HouseholdJoinRequest({
    required this.id,
    required this.householdId,
    required this.householdName,
    required this.inviteCode,
    required this.requesterUserId,
    required this.requesterName,
    this.requesterEmail,
    required this.status,
    required this.createdAt,
    this.respondedAt,
  });

  final String id;
  final String householdId;
  final String householdName;
  final String inviteCode;
  final String requesterUserId;
  final String requesterName;
  final String? requesterEmail;
  final JoinRequestStatus status;
  final DateTime createdAt;
  final DateTime? respondedAt;

  HouseholdJoinRequest copyWith({
    String? householdName,
    JoinRequestStatus? status,
    DateTime? respondedAt,
  }) {
    return HouseholdJoinRequest(
      id: id,
      householdId: householdId,
      householdName: householdName ?? this.householdName,
      inviteCode: inviteCode,
      requesterUserId: requesterUserId,
      requesterName: requesterName,
      requesterEmail: requesterEmail,
      status: status ?? this.status,
      createdAt: createdAt,
      respondedAt: respondedAt ?? this.respondedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'householdId': householdId,
        'householdName': householdName,
        'inviteCode': inviteCode,
        'requesterUserId': requesterUserId,
        'requesterName': requesterName,
        'requesterEmail': requesterEmail,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'respondedAt': respondedAt?.toIso8601String(),
      };

  factory HouseholdJoinRequest.fromJson(Map<String, dynamic> json) {
    final statusName = json['status'] as String? ?? '';
    final status = JoinRequestStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => JoinRequestStatus.pending,
    );
    return HouseholdJoinRequest(
      id: json['id'] as String? ?? '',
      householdId: json['householdId'] as String? ?? '',
      householdName: json['householdName'] as String? ?? 'My household',
      inviteCode: json['inviteCode'] as String? ?? '',
      requesterUserId: json['requesterUserId'] as String? ?? '',
      requesterName: json['requesterName'] as String? ?? '',
      requesterEmail: json['requesterEmail'] as String?,
      status: status,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      respondedAt: json['respondedAt'] != null
          ? DateTime.tryParse(json['respondedAt'] as String)
          : null,
    );
  }
}

class HouseholdShareRecord {
  const HouseholdShareRecord({
    required this.householdId,
    required this.householdName,
    required this.ownerUserId,
    required this.inviteCode,
    required this.members,
    required this.requests,
  });

  final String householdId;
  final String householdName;
  final String ownerUserId;
  final String inviteCode;
  final List<HouseholdMember> members;
  final List<HouseholdJoinRequest> requests;

  List<HouseholdJoinRequest> get pendingRequests => requests
      .where((r) => r.status == JoinRequestStatus.pending)
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  bool get isFull => members.length >= maxHouseholdMembers;

  int get remainingSlots =>
      (maxHouseholdMembers - members.length).clamp(0, maxHouseholdMembers);

  HouseholdShareRecord copyWith({
    String? householdName,
    String? inviteCode,
    List<HouseholdMember>? members,
    List<HouseholdJoinRequest>? requests,
  }) {
    return HouseholdShareRecord(
      householdId: householdId,
      householdName: householdName ?? this.householdName,
      ownerUserId: ownerUserId,
      inviteCode: inviteCode ?? this.inviteCode,
      members: members ?? this.members,
      requests: requests ?? this.requests,
    );
  }

  Map<String, dynamic> toJson() => {
        'householdId': householdId,
        'householdName': householdName,
        'ownerUserId': ownerUserId,
        'inviteCode': inviteCode,
        'members': [for (final m in members) m.toJson()],
        'requests': [for (final r in requests) r.toJson()],
      };

  factory HouseholdShareRecord.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'] as List<dynamic>? ?? const [];
    final rawRequests = json['requests'] as List<dynamic>? ?? const [];
    return HouseholdShareRecord(
      householdId: json['householdId'] as String? ?? '',
      householdName: json['householdName'] as String? ?? 'My household',
      ownerUserId: json['ownerUserId'] as String? ?? '',
      inviteCode: normalizeInviteCode(json['inviteCode'] as String? ?? ''),
      members: [
        for (final item in rawMembers)
          if (item is Map<String, dynamic>) HouseholdMember.fromJson(item),
      ],
      requests: [
        for (final item in rawRequests)
          if (item is Map<String, dynamic>)
            HouseholdJoinRequest.fromJson(item),
      ],
    );
  }
}

class HouseholdActionResult {
  const HouseholdActionResult._({
    required this.ok,
    this.error,
    this.request,
  });

  const HouseholdActionResult.success({HouseholdJoinRequest? request})
      : this._(ok: true, request: request);

  const HouseholdActionResult.failure(HouseholdInviteError error)
      : this._(ok: false, error: error);

  final bool ok;
  final HouseholdInviteError? error;
  final HouseholdJoinRequest? request;
}

enum HouseholdNotificationType { joinRequestReceived, joinRequestAccepted }

class HouseholdNotification {
  const HouseholdNotification({
    required this.id,
    required this.recipientUserId,
    required this.type,
    required this.householdId,
    required this.householdName,
    required this.actorName,
    this.requestId,
    required this.createdAt,
    this.isRead = false,
  });

  final String id;
  final String recipientUserId;
  final HouseholdNotificationType type;
  final String householdId;
  final String householdName;
  final String actorName;
  final String? requestId;
  final DateTime createdAt;
  final bool isRead;

  HouseholdNotification copyWith({
    bool? isRead,
    String? householdName,
  }) {
    return HouseholdNotification(
      id: id,
      recipientUserId: recipientUserId,
      type: type,
      householdId: householdId,
      householdName: householdName ?? this.householdName,
      actorName: actorName,
      requestId: requestId,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'recipientUserId': recipientUserId,
        'type': type.name,
        'householdId': householdId,
        'householdName': householdName,
        'actorName': actorName,
        'requestId': requestId,
        'createdAt': createdAt.toIso8601String(),
        'isRead': isRead,
      };

  factory HouseholdNotification.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? '';
    final type = HouseholdNotificationType.values.firstWhere(
      (t) => t.name == typeName,
      orElse: () => HouseholdNotificationType.joinRequestReceived,
    );
    return HouseholdNotification(
      id: json['id'] as String? ?? '',
      recipientUserId: json['recipientUserId'] as String? ?? '',
      type: type,
      householdId: json['householdId'] as String? ?? '',
      householdName: json['householdName'] as String? ?? 'My household',
      actorName: json['actorName'] as String? ?? '',
      requestId: json['requestId'] as String?,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      isRead: json['isRead'] as bool? ?? false,
    );
  }
}

/// Returns true when [name] is empty or a generic role placeholder rather than
/// a real member display name.
bool isPlaceholderMemberName(String? name) {
  final trimmed = name?.trim() ?? '';
  return trimmed.isEmpty ||
      trimmed == 'Owner' ||
      trimmed == 'Member' ||
      trimmed == 'เจ้าของบ้าน' ||
      trimmed == 'สมาชิก';
}

/// Resolves the best display label for a [member], preferring real names, then
/// current user's profile name, then email prefix, and finally role fallback.
String resolveMemberDisplayName({
  required HouseholdMember member,
  String? currentUserId,
  String? currentUserDisplayName,
  String? currentUserEmail,
  required String ownerFallback,
  required String memberFallback,
}) {
  final isCurrentUser = currentUserId != null && member.userId == currentUserId;
  if (isCurrentUser && !isPlaceholderMemberName(currentUserDisplayName)) {
    return currentUserDisplayName!.trim();
  }
  if (!isPlaceholderMemberName(member.displayName)) {
    return member.displayName.trim();
  }
  final memberEmail = member.email?.trim() ?? '';
  final fallbackEmail = isCurrentUser ? (currentUserEmail?.trim() ?? '') : '';
  final effectiveEmail = memberEmail.isNotEmpty ? memberEmail : fallbackEmail;
  if (effectiveEmail.isNotEmpty) {
    final atIdx = effectiveEmail.indexOf('@');
    if (atIdx > 0) return effectiveEmail.substring(0, atIdx);
    return effectiveEmail;
  }
  return member.isOwner ? ownerFallback : memberFallback;
}

/// Orders [homes] for [userId] with the oldest owned home first and
/// later-joined shared homes at the bottom.
List<HouseholdShareRecord> sortHomesForUser(
  List<HouseholdShareRecord> homes,
  String userId, {
  Map<String, DateTime> householdCreatedAt = const <String, DateTime>{},
}) {
  if (homes.length <= 1) return List<HouseholdShareRecord>.of(homes);

  DateTime homeSortTimestamp(HouseholdShareRecord home) {
    final isOwned = home.ownerUserId == userId;
    if (isOwned) {
      final created = householdCreatedAt[home.householdId];
      if (created != null) return created;
    }
    for (final member in home.members) {
      if (member.userId == userId) return member.joinedAt;
    }
    if (home.members.isNotEmpty) {
      var earliest = home.members.first.joinedAt;
      for (final member in home.members.skip(1)) {
        if (member.joinedAt.isBefore(earliest)) earliest = member.joinedAt;
      }
      return earliest;
    }
    return householdCreatedAt[home.householdId] ?? DateTime(9999);
  }

  final sorted = List<HouseholdShareRecord>.of(homes);
  sorted.sort((a, b) {
    final aGroup = a.ownerUserId == userId ? 0 : 1;
    final bGroup = b.ownerUserId == userId ? 0 : 1;
    if (aGroup != bGroup) return aGroup.compareTo(bGroup);
    final byTime = homeSortTimestamp(a).compareTo(homeSortTimestamp(b));
    if (byTime != 0) return byTime;
    return a.householdId.compareTo(b.householdId);
  });
  return sorted;
}
