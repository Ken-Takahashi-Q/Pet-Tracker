#!/usr/bin/env python3
"""Show cloud-backup status inside the "Unlink Google account?" dialog.

Run from the repo root (after apply.py):   python apply2.py
Safe to run more than once; keeps each file's line endings.
"""
import re
import sys
from pathlib import Path

ROOT = Path.cwd()
problems = []


def read(p):
    return p.read_bytes().decode("utf-8")


def write(p, t):
    p.write_bytes(t.encode("utf-8"))


def eol_of(t):
    return "\r\n" if "\r\n" in t else "\n"


WIDGET = '''import 'package:flutter_riverpod/flutter_riverpod.dart';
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
'''

# 1) widget file
wp = ROOT / "lib/core/widgets/backup_status_line.dart"
if wp.exists():
    print("ok       backup_status_line.dart already exists")
else:
    write(wp, WIDGET)
    print("created  lib/core/widgets/backup_status_line.dart")

# 2) strings
sp = ROOT / "lib/core/l10n/app_strings.dart"
st = read(sp)
if "backupIncompleteWarning" in st:
    print("ok       strings already present")
else:
    m = re.search(r"^[ \t]*String get cloudBackup\b", st, re.M)
    if not m:
        problems.append("app_strings.dart: run apply.py first (cloudBackup string missing)")
    else:
        e = eol_of(st)
        add = (
            "  String get backupComplete =>" + e
            + "      isThai ? 'สำรองข้อมูลเสร็จแล้ว' : 'Backup complete';" + e
            + "  String get backupIncompleteWarning => isThai" + e
            + "      ? 'ยังสำรองไม่เสร็จ ข้อมูลล่าสุดอาจอยู่บนเครื่องนี้เท่านั้น'" + e
            + "      : 'Backup not finished - latest changes may exist only on this device';" + e
        )
        st = st[: m.start()] + add + st[m.start():]
        write(sp, st)
        print("added    strings in app_strings.dart")

# 3) auth_screen unlink dialog
ap = ROOT / "lib/features/auth/auth_screen.dart"
a = read(ap)
if "BackupStatusLine(" in a:
    print("ok       unlink dialog already shows backup status")
else:
    e = eol_of(a)
    fn = a.find("Future<void> _confirmUnlinkGoogle(")
    if fn < 0:
        problems.append("auth_screen.dart: _confirmUnlinkGoogle not found")
    else:
        body_old = re.compile(r"content:\s*Text\(s\.unlinkGoogleConfirmBody\),")
        mb = body_old.search(a, fn)
        sd = re.compile(r"final confirmed = await showDialog<bool>\(").search(a, fn)
        if not mb or not sd:
            problems.append("auth_screen.dart: could not find the dialog content/showDialog inside _confirmUnlinkGoogle")
        else:
            # replace content first (it is after showDialog), then insert flush
            new_content = (
                "content: Column(" + e
                + "            mainAxisSize: MainAxisSize.min," + e
                + "            crossAxisAlignment: CrossAxisAlignment.start," + e
                + "            children: [" + e
                + "              Text(s.unlinkGoogleConfirmBody)," + e
                + "              const SizedBox(height: 14)," + e
                + "              BackupStatusLine(s: s)," + e
                + "            ]," + e
                + "          ),"
            )
            a = a[: mb.start()] + new_content + a[mb.end():]
            flush = (
                "// Push pending changes while still signed in; unlinking ends this session." + e
                + "    unawaited(ref.read(firestoreSyncProvider).flushNow(force: true));" + e
                + "    "
            )
            a = a[: sd.start()] + flush + a[sd.start():]
            need = [
                "import '../../core/widgets/backup_status_line.dart';",
                "import '../../data/remote/firestore_sync_service.dart';",
            ]
            missing = [i for i in need if i not in a]
            imports = list(re.finditer(r"^import [^\r\n]*;", a, re.M))
            if missing and imports:
                last = imports[-1]
                a = a[: last.end()] + "".join(e + i for i in missing) + a[last.end():]
            elif missing:
                problems.append("auth_screen.dart: no import block found")
            write(ap, a)
            print("updated  lib/features/auth/auth_screen.dart")

print()
if problems:
    print("NEEDS ATTENTION:")
    for p in problems:
        print(" -", p)
    sys.exit(1)
print("Done. Next: flutter analyze && flutter test")