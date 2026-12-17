import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';

/// Asks the user to confirm account deletion, then starts the 30-day restore
/// period and signs them out. It is opened from the bottom of Settings,
/// deliberately away from the Sign out button so it is hard to hit by accident.
Future<void> confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
  final s = ref.read(stringsProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: AppColors.overdue,
        ),
        title: Text(s.deleteAccountConfirmTitle),
        content: Text(s.deleteAccountConfirmBody),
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
            child: Text(s.deleteAccount),
          ),
        ],
      );
    },
  );
  if (confirmed != true) return;

  final requested =
      await ref.read(authProvider.notifier).requestAccountDeletion();
  if (requested) {
    messenger?.showSnackBar(SnackBar(content: Text(s.deleteAccountScheduled)));
    return;
  }
  final error = ref.read(authProvider).errorMessage;
  if (error != null && error.isNotEmpty) {
    messenger?.showSnackBar(SnackBar(content: Text(error)));
  }
}
