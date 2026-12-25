import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/billing/revenuecat_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ambient_background.dart';
import '../../core/widgets/app_skeleton.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/inline_field_error.dart';
import '../../core/widgets/subscription_modal.dart';
import '../../data/local/database_providers.dart';
import '../../data/remote/household_invite_service.dart';
import '../../domain/household_sharing.dart';
import 'create_home_dialog.dart';

/// Manage home name, 6-letter invite code, up to 4 members, and join requests.
class HouseholdScreen extends ConsumerStatefulWidget {
  const HouseholdScreen({super.key});

  @override
  ConsumerState<HouseholdScreen> createState() => _HouseholdScreenState();
}

class _HouseholdScreenState extends ConsumerState<HouseholdScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();

  bool _editingName = false;
  bool _savingName = false;
  String? _nameError;
  String? _nameFeedback;

  String? _joinError;
  String? _requestActionError;
  bool _copiedFeedback = false;

  Future<void> _confirmRemoveMember(
    HouseholdMember member,
    AppStrings s,
  ) async {
    final memberLabel = _displayMemberName(
      member,
      ref.read(authProvider).user,
      s,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(s.removeMemberConfirmTitle),
        content: Text(s.removeMemberConfirmBody(memberLabel)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.overdue,
              foregroundColor: Colors.white,
            ),
            child: Text(s.removeMember),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref
        .read(householdShareControllerProvider.notifier)
        .removeMember(member.userId);
    HapticFeedback.mediumImpact();
  }

  Future<void> _confirmLeaveOrDelete({
    required AppStrings s,
    required String homeName,
    required bool isOwner,
    String? householdId,
  }) async {
    final display = _displayHomeName(homeName, s);
    final expectedEmail = ref.read(authProvider).user?.email.trim() ?? '';
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            if (!isOwner) {
              return AlertDialog(
                title: Text(s.leaveHomeConfirmTitle),
                content: Text(s.leaveHomeConfirmBody(display)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: Text(s.cancel),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.overdue,
                      foregroundColor: Colors.white,
                    ),
                    child: Text(s.leaveHome),
                  ),
                ],
              );
            }
            return _DeleteHomeConfirmDialog(
              s: s,
              homeDisplayName: display,
              expectedEmail: expectedEmail,
            );
          },
        ) ??
        false;

    if (!confirmed || !mounted) return;
    final notifier = ref.read(householdShareControllerProvider.notifier);
    if (isOwner) {
      await notifier.deleteActiveHome();
    } else if (householdId != null && householdId.isNotEmpty) {
      await notifier.leaveHome(householdId);
    } else {
      await notifier.leaveActiveHome();
    }
    HapticFeedback.mediumImpact();
  }

  String _displayMemberName(
    HouseholdMember member,
    AuthUser? authUser,
    AppStrings s,
  ) {
    return resolveMemberDisplayName(
      member: member,
      currentUserId: authUser?.id,
      currentUserDisplayName: authUser?.displayName,
      currentUserEmail: authUser?.email,
      ownerFallback: s.ownerRole,
      memberFallback: s.memberRole,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  String _displayHomeName(String rawName, AppStrings s) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty || trimmed == 'My household') return s.myHousehold;
    return trimmed;
  }

  void _startEditingName(String currentName, AppStrings s) {
    setState(() {
      _editingName = true;
      _nameController.text = _displayHomeName(currentName, s);
      _nameError = null;
      _nameFeedback = null;
    });
  }

  Future<void> _saveName(AppStrings s) async {
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _nameError = s.enterHomeNameWarning);
      return;
    }
    setState(() {
      _savingName = true;
      _nameError = null;
    });
    try {
      await ref
          .read(householdShareControllerProvider.notifier)
          .renameHome(trimmed);
      HapticFeedback.mediumImpact();
      if (mounted) {
        setState(() {
          _editingName = false;
          _nameFeedback = s.homeNameSaved;
        });
      }
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    HapticFeedback.lightImpact();
    if (mounted) {
      setState(() => _copiedFeedback = true);
    }
  }

  Future<bool> _sendRequest(AppStrings s) async {
    final raw = _codeController.text;
    if (!isValidInviteCode(raw)) {
      setState(() {
        _joinError = s.householdInviteErrorMessage(
          HouseholdInviteError.invalidCode,
        );
      });
      return false;
    }

    setState(() => _joinError = null);
    final result = await ref
        .read(householdShareControllerProvider.notifier)
        .sendJoinRequest(raw);
    if (!mounted) return false;
    if (!result.ok) {
      setState(() {
        _joinError = s.householdInviteErrorMessage(
          result.error ?? HouseholdInviteError.codeNotFound,
          maxHomes: maxHomesPerUser,
        );
      });
      return false;
    }

    HapticFeedback.mediumImpact();
    _codeController.clear();
    return true;
  }

  Future<void> _showJoinHomeModal(AppStrings s) async {
    var modalSending = false;
    _codeController.clear();
    setState(() {
      _joinError = null;
    });
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      barrierColor: AppColors.ink.withValues(alpha: 0.35),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final theme = Theme.of(sheetContext);
          final onSurface = theme.colorScheme.onSurface;
          final subtextColor = theme.colorScheme.onSurfaceVariant;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              MediaQuery.of(sheetContext).viewInsets.bottom + 20,
            ),
            child: GlassSurface(
              borderRadius: 28,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: onSurface.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    s.joinAHome,
                    style: AppTheme.headingStyle(
                      fontSize: 22,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.isThai
                        ? 'กรอกรหัสเชิญ 6 ตัวอักษรเพื่อส่งคำขอเข้าร่วมบ้าน'
                        : 'Enter the 6-letter invite code to request access to a home.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: subtextColor,
                    ),
                  ),
                  const SizedBox(height: 14),
                  GlassSurface(
                    borderRadius: 16,
                    enableBlur: false,
                    borderColor: _joinError != null ? AppColors.overdue : null,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: TextField(
                      autofocus: true,
                      controller: _codeController,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z]')),
                        LengthLimitingTextInputFormatter(6),
                        const _UpperCaseTextFormatter(),
                      ],
                      onChanged: (_) {
                        setState(() => _joinError = null);
                        setSheetState(() {});
                      },
                      style: AppTheme.headingStyle(
                        fontSize: 20,
                        color: onSurface,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: s.enterInviteCodeHint,
                        hintStyle: theme.textTheme.bodyMedium?.copyWith(
                          color: subtextColor,
                        ),
                      ),
                    ),
                  ),
                  InlineFieldError(message: _joinError),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: modalSending
                          ? null
                          : () async {
                              setSheetState(() => modalSending = true);
                              final sent = await _sendRequest(s);
                              if (sent && sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              } else if (sheetContext.mounted) {
                                setSheetState(() => modalSending = false);
                              }
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.peach,
                        foregroundColor: AppColors.ink,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: modalSending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              s.sendInvitationRequest,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _respond({
    required String requestId,
    required bool accept,
    required AppStrings s,
  }) async {
    setState(() => _requestActionError = null);
    final result = await ref
        .read(householdShareControllerProvider.notifier)
        .respondToRequest(requestId: requestId, accept: accept);
    if (!mounted) return;
    if (!result.ok && result.error != null) {
      setState(() {
        _requestActionError = s.householdInviteErrorMessage(
          result.error!,
          maxHomes: maxHomesPerUser,
        );
      });
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final isDark = theme.brightness == Brightness.dark;

    final activeHouseholdAsync = ref.watch(activeHouseholdStreamProvider);
    final household = activeHouseholdAsync.valueOrNull;
    final shareState = ref.watch(householdShareControllerProvider);
    final authUser = ref.watch(authProvider).user;
    final isSubscribed = ref.watch(isProProvider);
    const homeLimit = maxHomesPerUser;

    final record = shareState.activeRecord;
    final switchingId = shareState.switchingHouseholdId;
    final streamedHome = activeHouseholdAsync.valueOrNull;
    final expectedHomeId = switchingId ?? record?.householdId;
    final streamMismatch =
        expectedHomeId != null &&
        streamedHome != null &&
        streamedHome.id != expectedHomeId;
    final isSwitchingHome =
        switchingId != null ||
        streamMismatch ||
        (shareState.isLoading && record == null) ||
        (activeHouseholdAsync.isLoading && streamedHome == null);
    final homeName = household?.name ?? record?.householdName ?? s.myHousehold;
    final activeId = switchingId ?? household?.id ?? record?.householdId;
    final isOwner =
        record != null && authUser != null && record.ownerUserId == authUser.id;
    final members = record?.members ?? const <HouseholdMember>[];
    final pendingRequests =
        record?.pendingRequests ?? const <HouseholdJoinRequest>[];
    final pendingSentRequests = shareState.sentRequests
        .where((req) => req.status == JoinRequestStatus.pending)
        .toList();
    final userHomes = shareState.userHomes;
    final ownedCount = authUser == null
        ? 0
        : userHomes.where((h) => h.ownerUserId == authUser.id).length;
    final canCreateHome =
        authUser != null &&
        ownedCount < maxOwnedHomesPerUser &&
        userHomes.length < homeLimit;
    final showCreateHomeAction =
        authUser != null &&
        ownedCount < maxOwnedHomesPerUser &&
        userHomes.length < homeLimit;

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  PressableScale(
                    onTap: () {
                      if (context.canPop()) context.pop();
                    },
                    child: GlassSurface(
                      borderRadius: 22,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: Icon(Icons.chevron_left, color: onSurface),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    s.households,
                    style: AppTheme.headingStyle(
                      fontSize: 22,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(width: 44),
                ],
              ),
              const SizedBox(height: 14),
              if (isPremiumUiEnabled && !isSubscribed) ...[
                PressableScale(
                  onTap: () => showSubscriptionModal(context),
                  child: GlassSurface(
                    borderRadius: 20,
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppColors.butter,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.workspace_premium_rounded,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.isThai
                                    ? 'สมาชิก Premium'
                                    : 'Premium membership',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: onSurface,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                s.isThai
                                    ? 'Premium เพิ่มรูปกิจกรรมได้สูงสุด 3 รูป'
                                    : 'Premium: up to 3 photos per activity.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: subtextColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!kBillingPurchaseEnabled) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.peach.withValues(alpha: 0.24),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              s.comingSoonBadge,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: onSurface,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Icon(Icons.chevron_right_rounded, color: subtextColor),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // 0. All Homes Switcher & Join Home Action
              if (userHomes.isNotEmpty) ...[
                GlassSurface(
                  borderRadius: 20,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.yourHomesSection,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: subtextColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final home in userHomes)
                        Builder(
                          builder: (context) {
                            final isSelected = home.householdId == activeId;
                            final isHomeOwner =
                                authUser != null &&
                                home.ownerUserId == authUser.id;
                            final memberNamesSummary = home.members
                                .map((m) => _displayMemberName(m, authUser, s))
                                .join(', ');
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  if (isSelected) return;
                                  setState(() {
                                    _editingName = false;
                                    _nameError = null;
                                    _nameFeedback = null;
                                    _copiedFeedback = false;
                                  });
                                  ref
                                      .read(
                                        householdShareControllerProvider
                                            .notifier,
                                      )
                                      .selectHome(home.householdId);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.peach.withValues(
                                            alpha: isDark ? 0.22 : 0.28,
                                          )
                                        : (isDark
                                              ? Colors.white.withValues(
                                                  alpha: 0.05,
                                                )
                                              : Colors.white.withValues(
                                                  alpha: 0.45,
                                                )),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isSelected
                                          ? AppColors.peach
                                          : onSurface.withValues(alpha: 0.08),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        isSelected
                                            ? Icons.home_rounded
                                            : Icons.home_outlined,
                                        size: 18,
                                        color: isSelected
                                            ? AppColors.ctaEnd
                                            : onSurface,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    _displayHomeName(
                                                      home.householdName,
                                                      s,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: theme
                                                        .textTheme
                                                        .bodyMedium
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: onSurface,
                                                        ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: isHomeOwner
                                                        ? AppColors.butter
                                                        : onSurface.withValues(
                                                            alpha: 0.08,
                                                          ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    isHomeOwner
                                                        ? s.ownerRole
                                                        : s.memberRole,
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: isHomeOwner
                                                              ? AppColors.ink
                                                              : onSurface,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${home.members.length}/$maxHouseholdMembers · $memberNamesSummary',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: subtextColor,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (!isHomeOwner)
                                        IconButton(
                                          tooltip: s.leaveHome,
                                          visualDensity: VisualDensity.compact,
                                          constraints: const BoxConstraints(
                                            minWidth: 32,
                                            minHeight: 32,
                                          ),
                                          onPressed: () =>
                                              _confirmLeaveOrDelete(
                                                s: s,
                                                homeName: home.householdName,
                                                isOwner: false,
                                                householdId: home.householdId,
                                              ),
                                          icon: const Icon(
                                            Icons.logout_rounded,
                                            size: 17,
                                            color: AppColors.overdue,
                                          ),
                                        ),
                                      if (switchingId == home.householdId)
                                        const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      else if (isSelected)
                                        const Icon(
                                          Icons.check_rounded,
                                          size: 18,
                                          color: AppColors.secondary,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed: () => _showJoinHomeModal(s),
                          icon: const Icon(Icons.group_add_outlined),
                          label: Text(
                            s.isThai ? 'เข้าร่วมบ้าน' : 'Join a home',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (pendingSentRequests.isNotEmpty) ...[
                for (final req in pendingSentRequests)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassSurface(
                      borderRadius: 16,
                      enableBlur: false,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _displayHomeName(req.householdName, s),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: onSurface,
                                  ),
                                ),
                                Text(
                                  req.inviteCode,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: subtextColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _StatusBadge(status: req.status, s: s),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 2),
              ],

              if (isSwitchingHome)
                const HouseholdDetailSkeleton()
              else ...[
                // 1. Compact Home Name Card
                GlassSurface(
                  borderRadius: 20,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.home_outlined, color: onSurface, size: 18),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              s.homeNameLabel,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: subtextColor,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (isOwner && !_editingName)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                              ),
                              onPressed: () => _startEditingName(homeName, s),
                              icon: const Icon(Icons.edit_outlined, size: 15),
                              label: Text(s.edit),
                            ),
                        ],
                      ),
                      if (_editingName) ...[
                        const SizedBox(height: 6),
                        GlassSurface(
                          borderRadius: 14,
                          enableBlur: false,
                          borderColor: _nameError != null
                              ? AppColors.overdue
                              : null,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: TextField(
                            controller: _nameController,
                            autofocus: true,
                            maxLength: 60,
                            textCapitalization: TextCapitalization.words,
                            onChanged: (_) => setState(() => _nameError = null),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              counterText: '',
                              hintText: s.homeNameHint,
                            ),
                          ),
                        ),
                        InlineFieldError(message: _nameError),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _savingName
                                    ? null
                                    : () => setState(() {
                                        _editingName = false;
                                        _nameError = null;
                                      }),
                                child: Text(s.cancel),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: _savingName
                                    ? null
                                    : () => _saveName(s),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.peach,
                                  foregroundColor: AppColors.ink,
                                ),
                                child: Text(s.save),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        const SizedBox(height: 2),
                        Text(
                          _displayHomeName(homeName, s),
                          style: AppTheme.headingStyle(
                            fontSize: 18,
                            color: onSurface,
                          ),
                        ),
                        if (_nameFeedback != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _nameFeedback!,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: AppColors.secondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // 2. Compact 6-Letter Invite Code Card
                if (record != null) ...[
                  GlassSurface(
                    borderRadius: 20,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.homeInviteCode,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: subtextColor,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.homeInviteCodeHint,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: subtextColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.white.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(
                                alpha: isDark ? 0.16 : 0.78,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: SelectableText(
                                  record.inviteCode.split('').join(' '),
                                  style: AppTheme.headingStyle(
                                    fontSize: 19,
                                    color: onSurface,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: _copiedFeedback
                                    ? s.codeCopied
                                    : s.copyCode,
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(
                                  minWidth: 34,
                                  minHeight: 34,
                                ),
                                onPressed: () => _copyCode(record.inviteCode),
                                icon: Icon(
                                  _copiedFeedback
                                      ? Icons.check_rounded
                                      : Icons.copy_rounded,
                                  size: 18,
                                  color: _copiedFeedback
                                      ? AppColors.secondary
                                      : onSurface,
                                ),
                              ),
                              if (isOwner)
                                IconButton(
                                  tooltip: s.regenerateCode,
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  onPressed: () {
                                    setState(() => _copiedFeedback = false);
                                    ref
                                        .read(
                                          householdShareControllerProvider
                                              .notifier,
                                        )
                                        .regenerateCode();
                                  },
                                  icon: Icon(
                                    Icons.refresh_rounded,
                                    size: 18,
                                    color: onSurface,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 3. Members Card (max 4)
                  GlassSurface(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              s.membersCount(
                                members.length,
                                maxHouseholdMembers,
                              ),
                              style: AppTheme.headingStyle(
                                fontSize: 18,
                                color: onSurface,
                              ),
                            ),
                            if (record.isFull)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.peach.withValues(
                                    alpha: 0.32,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  s.homeFullBadge,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: onSurface,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        for (final member in members)
                          Builder(
                            builder: (context) {
                              final memberName = _displayMemberName(
                                member,
                                authUser,
                                s,
                              );
                              final isCurrentUser =
                                  authUser != null &&
                                  member.userId == authUser.id;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: member.isOwner
                                          ? AppColors.peach
                                          : AppColors.secondary.withValues(
                                              alpha: 0.25,
                                            ),
                                      child: Text(
                                        (memberName.isNotEmpty
                                                ? memberName[0]
                                                : 'M')
                                            .toUpperCase(),
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.ink,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            isCurrentUser
                                                ? '$memberName (${s.youLabel})'
                                                : memberName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  color: onSurface,
                                                ),
                                          ),
                                          if (member.email != null &&
                                              member.email!.isNotEmpty)
                                            Text(
                                              member.email!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: subtextColor,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: member.isOwner
                                            ? AppColors.butter
                                            : onSurface.withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        member.isOwner
                                            ? s.ownerRole
                                            : s.memberRole,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: member.isOwner
                                                  ? AppColors.ink
                                                  : onSurface,
                                            ),
                                      ),
                                    ),
                                    if (isOwner && !member.isOwner)
                                      IconButton(
                                        tooltip: s.removeMember,
                                        onPressed: () =>
                                            _confirmRemoveMember(member, s),
                                        icon: Icon(
                                          Icons.person_remove_outlined,
                                          size: 18,
                                          color: subtextColor,
                                        ),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 4. Owner Pending Join Requests Card
                  if (isOwner) ...[
                    GlassSurface(
                      borderRadius: 24,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.pendingRequests,
                            style: AppTheme.headingStyle(
                              fontSize: 18,
                              color: onSurface,
                            ),
                          ),
                          InlineFieldError(message: _requestActionError),
                          const SizedBox(height: 8),
                          if (pendingRequests.isEmpty)
                            Text(
                              s.noPendingRequests,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: subtextColor,
                              ),
                            )
                          else
                            for (final req in pendingRequests)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: GlassSurface(
                                  borderRadius: 18,
                                  enableBlur: false,
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        req.requesterName,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: onSurface,
                                            ),
                                      ),
                                      if (req.requesterEmail != null &&
                                          req.requesterEmail!.isNotEmpty)
                                        Text(
                                          req.requesterEmail!,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(color: subtextColor),
                                        ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: OutlinedButton(
                                              onPressed: () => _respond(
                                                requestId: req.id,
                                                accept: false,
                                                s: s,
                                              ),
                                              child: Text(s.decline),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: FilledButton(
                                              onPressed: () => _respond(
                                                requestId: req.id,
                                                accept: true,
                                                s: s,
                                              ),
                                              style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    AppColors.peach,
                                                foregroundColor: AppColors.ink,
                                              ),
                                              child: Text(s.accept),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Create new home action (when eligible or Pro-gated).
                  if (showCreateHomeAction)
                    GlassSurface(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(14),
                      child: SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: canCreateHome
                              ? () => showCreateHomeDialog(context, ref)
                              : (isPremiumUiEnabled
                                    ? () => showSubscriptionModal(context)
                                    : null),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.peach,
                            foregroundColor: AppColors.ink,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                          ),
                          icon: const Icon(Icons.add_home_outlined),
                          label: Text(
                            s.createHome,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                ],
                if (record != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmLeaveOrDelete(
                        s: s,
                        homeName: homeName,
                        isOwner: isOwner,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.overdue,
                        side: BorderSide(
                          color: AppColors.overdue.withValues(alpha: 0.55),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      icon: Icon(
                        isOwner
                            ? Icons.delete_outline_rounded
                            : Icons.logout_rounded,
                        size: 18,
                      ),
                      label: Text(
                        isOwner ? s.deleteHome : s.leaveHome,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  const _UpperCaseTextFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status, required this.s});

  final JoinRequestStatus status;
  final AppStrings s;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      JoinRequestStatus.pending => (s.statusPending, AppColors.butter),
      JoinRequestStatus.accepted => (
        s.statusAccepted,
        AppColors.secondary.withValues(alpha: 0.28),
      ),
      JoinRequestStatus.declined => (
        s.statusDeclined,
        AppColors.overdue.withValues(alpha: 0.22),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _DeleteHomeConfirmDialog extends StatefulWidget {
  const _DeleteHomeConfirmDialog({
    required this.s,
    required this.homeDisplayName,
    required this.expectedEmail,
  });

  final AppStrings s;
  final String homeDisplayName;
  final String expectedEmail;

  @override
  State<_DeleteHomeConfirmDialog> createState() =>
      _DeleteHomeConfirmDialogState();
}

class _DeleteHomeConfirmDialogState extends State<_DeleteHomeConfirmDialog> {
  final TextEditingController _emailController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final expected = widget.expectedEmail;
    final matchesEmail =
        expected.isEmpty ||
        _emailController.text.trim().toLowerCase() == expected.toLowerCase();

    return AlertDialog(
      scrollable: true,
      title: Text(s.deleteHomeConfirmTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.deleteHomeConfirmBody(widget.homeDisplayName)),
          if (expected.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              s.typeEmailToConfirmDelete(),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: expected,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: matchesEmail
              ? () => Navigator.of(context).pop(true)
              : null,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.overdue,
            foregroundColor: Colors.white,
          ),
          child: Text(s.deleteHome),
        ),
      ],
    );
  }
}
