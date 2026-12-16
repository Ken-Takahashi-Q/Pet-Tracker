import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/remote/firestore_sync_service.dart';
import '../../data/remote/sync_status.dart';
import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

/// One-line cloud-backup status ("Backup complete" / "Backing up..." /
/// "Not finished"). Reusable in any confirmation dialog.
class BackupStatusLine extends ConsumerWidget {
  const BackupStatusLine({super.key, required this.s});

  final AppStrings s;

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coordinator = ref.watch(firestoreSyncProvider);
    final okColor = Theme.of(context).colorScheme.primary;
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: coordinator.status,
      builder: (context, st, _) {
        Widget leading;
        String text;
        Color color;
        if (st.phase == SyncPhase.error) {
          leading = const Icon(Icons.cloud_off_outlined, size: 18);
          text = s.backupIncompleteWarning;
          color = AppColors.overdue;
        } else if (st.unsyncablePets > 0) {
          leading = const Icon(Icons.warning_amber_outlined, size: 18);
          text = s.backupUnsyncablePets(st.unsyncablePets);
          color = AppColors.overdue;
        } else if (st.phase == SyncPhase.syncing) {
          leading = const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          );
          text = s.backupSyncing;
          color = Theme.of(context).colorScheme.onSurface;
        } else if (st.phase == SyncPhase.pending) {
          leading = const Icon(Icons.cloud_queue_outlined, size: 18);
          text = s.backupIncompleteWarning;
          color = AppColors.overdue;
        } else {
          leading = const Icon(Icons.cloud_done_outlined, size: 18);
          text = st.lastSyncedAt == null
              ? s.backupComplete
              : '${s.backupComplete} · ${_hhmm(st.lastSyncedAt!)}';
          color = okColor;
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTheme(
              data: IconThemeData(color: color, size: 18),
              child: leading,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        );
      },
    );
  }
}
