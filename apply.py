#!/usr/bin/env python3
"""
Pet-Tracker: combined patcher v2, written against the local files
(uses the existing SyncStatus / BackupStatusLine / flushNow code). Run ONLY
this one; do not run the older apply_*.py scripts.

  - Removes the "Unlink Google account" button and its dialog from the account
    page. AuthNotifier.unlinkGoogleAccount() and its strings are KEPT because
    test/auth_provider_test.dart still uses them.
  - Adds "Back up now" (calls FirestoreSyncCoordinator.backupNow()) plus the
    existing BackupStatusLine and an Account ID line.
  - Backup pushes EVERY local household/pet/event/reminder/subcategory,
    whatever `createdBy` says, so "not backed up" pets get saved.

Anchors are located by start/end markers where possible, so small local edits
do not break it. All-or-nothing: if any step fails, nothing is written.

Usage (repo root):
  python apply_all.py --dry-run
  python apply_all.py
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

# (kind, file, description, start/anchor, end, new, check)
PATCHES = [
    ('exact', 'lib/core/l10n/app_strings.dart', 'Add backup button strings', '  String get unlinkGoogleAccount =>', None, "  String get backupNowButton =>\n      isThai ? 'สำรองข้อมูลตอนนี้' : 'Back up now';\n  String get backupButtonRunning =>\n      isThai ? 'กำลังสำรองข้อมูล...' : 'Backing up...';\n  String get accountUidLabel => isThai ? 'รหัสบัญชี' : 'Account ID';\n  String get unlinkGoogleAccount =>", None),
    ('exact', 'lib/data/local/app_database.dart', 'Add AppDatabase.getAllLocalRecords', '  /// Returns all local records (including soft-deleted rows) belonging to\n', None, '  /// Returns every local household, pet, event, reminder and activity\n  /// subcategory (including soft-deleted rows) regardless of `createdBy`.\n  /// Used by the manual "Back up now" button.\n  Future<UserSyncSnapshot> getAllLocalRecords() async {\n    final subcategoryRows =\n        await customSelect(\'SELECT * FROM activity_subcategories\').get();\n    return UserSyncSnapshot(\n      households: await select(households).get(),\n      pets: await select(pets).get(),\n      events: await select(events).get(),\n      reminders: await select(reminders).get(),\n      activitySubcategories:\n          subcategoryRows.map(_activitySubcategoryFromRow).toList(),\n    );\n  }\n\n  /// Returns all local records (including soft-deleted rows) belonging to\n', None),
    ('exact', 'lib/data/remote/firestore_sync_service.dart', 'pushUserSnapshot: includeAllOwners param', '    UserSyncSnapshot snapshot, {\n    bool throwOnError = false,\n    bool rethrowErrors = false,\n', '', '    UserSyncSnapshot snapshot, {\n    bool throwOnError = false,\n    bool rethrowErrors = false,\n    bool includeAllOwners = false,\n', None),
    ('exact', 'lib/data/remote/firestore_sync_service.dart', 'pushUserSnapshot: ignore createdBy', '          .where((h) => h.createdBy == userId)\n', None, '          .where((h) => includeAllOwners || h.createdBy == userId)\n', None),
    ('exact', 'lib/data/remote/firestore_sync_service.dart', '_pushOnce: param + snapshot source', '    bool surfaceErrors = false,\n  }) async {\n    await _ensureRemoteAuth(userId);\n    final snapshot = await _db.getAllRecordsForUser(userId);\n', None, '    bool surfaceErrors = false,\n    bool includeAllOwners = false,\n  }) async {\n    await _ensureRemoteAuth(userId);\n    final allOwners = includeAllOwners || _pushAllOwnersFor == userId;\n    final snapshot = allOwners\n        ? await _db.getAllLocalRecords()\n        : await _db.getAllRecordsForUser(userId);\n', None),
    ('exact', 'lib/data/remote/firestore_sync_service.dart', '_pushOnce: pass flag to adapter', '          rethrowErrors: surfaceErrors,\n        );\n      } else if (!snapshot.isEmpty) {', None, '          rethrowErrors: surfaceErrors,\n          includeAllOwners: allOwners,\n        );\n      } else if (!snapshot.isEmpty) {', None),
    ('exact', 'lib/data/remote/firestore_sync_service.dart', 'Add backupNow()', '  void _setStatus(\n', None, '  /// After a manual backup, pushes for this user include every local record\n  /// (any `createdBy`) until the user changes.\n  String? _pushAllOwnersFor;\n\n  /// Manual "back up now": pushes EVERY local record to this user\'s cloud\n  /// space regardless of `createdBy`, waits for the server, and updates\n  /// [status]. Returns `false` if it could not complete.\n  Future<bool> backupNow() async {\n    final userId = _activeUserId;\n    if (_disposed || userId == null || userId.isEmpty) return false;\n    if (!_initialPullDone || _initialPullUserId != userId) return false;\n    final epoch = _userEpoch;\n    _debounceTimer?.cancel();\n    _retryTimer?.cancel();\n    final inFlight = _inFlightPush;\n    if (inFlight != null) {\n      try {\n        await inFlight;\n      } catch (_) {}\n    }\n    _setStatus(epoch, phase: SyncPhase.syncing);\n    try {\n      _pushAllOwnersFor = userId;\n      await _pushOnce(\n        userId,\n        throwOnError: true,\n        surfaceErrors: true,\n        includeAllOwners: true,\n      ).timeout(const Duration(seconds: 25));\n      await _onPushSuccess(userId, epoch);\n      return true;\n    } catch (e) {\n      _pushAllOwnersFor = null;\n      debugPrint(\'Manual backup failed for $userId: $e\');\n      _onPushFailure(userId, epoch, e);\n      return false;\n    }\n  }\n\n  void _setStatus(\n', None),
    ('exact', 'lib/data/remote/firestore_sync_service.dart', '_onPushSuccess: no stray warning after backup-all', '      final stray = await _db.getUnsyncablePets(\n', None, '      final stray = _pushAllOwnersFor == userId\n          ? const <Pet>[]\n          : await _db.getUnsyncablePets(\n', None),
    ('range', 'lib/features/auth/auth_screen.dart', 'Replace Unlink button with Backup button', '                  SizedBox(\n                    height: 44,\n                    child: OutlinedButton.icon(\n                      onPressed: auth.isLoading\n                          ? null\n                          : () => _confirmUnlinkGoogle', '                ],\n              ),\n            ),\n          ),\n        const SizedBox(height: 18),', "                  _BackupButton(enabled: !auth.isLoading),\n                  const SizedBox(height: 8),\n                  BackupStatusLine(s: s),\n                  const SizedBox(height: 10),\n                  SelectableText(\n                    '${s.accountUidLabel}: ${user.id}',\n                    style: theme.textTheme.bodySmall?.copyWith(\n                      color: subtextColor,\n                    ),\n                  ),\n", None),
    ('range', 'lib/features/auth/auth_screen.dart', 'Remove unlink dialog', '\n  Future<void> _confirmUnlinkGoogle(', '\n  Future<void> _showEditDisplayNameDialog(', '', 'one_member'),
    ('exact', 'lib/features/auth/auth_screen.dart', 'Add _BackupButton widget', 'class _LoginLanguageSwitch extends ConsumerWidget {', None, 'class _BackupButton extends ConsumerStatefulWidget {\n  const _BackupButton({required this.enabled});\n\n  final bool enabled;\n\n  @override\n  ConsumerState<_BackupButton> createState() => _BackupButtonState();\n}\n\nclass _BackupButtonState extends ConsumerState<_BackupButton> {\n  bool _busy = false;\n\n  Future<void> _run() async {\n    setState(() => _busy = true);\n    await ref.read(firestoreSyncProvider).backupNow();\n    if (!mounted) return;\n    setState(() => _busy = false);\n  }\n\n  @override\n  Widget build(BuildContext context) {\n    final s = ref.watch(stringsProvider);\n    return SizedBox(\n      height: 44,\n      child: OutlinedButton.icon(\n        onPressed: (_busy || !widget.enabled) ? null : _run,\n        icon: _busy\n            ? const SizedBox(\n                width: 18,\n                height: 18,\n                child: CircularProgressIndicator(strokeWidth: 2),\n              )\n            : const Icon(Icons.cloud_upload_outlined, size: 18),\n        label: Text(_busy ? s.backupButtonRunning : s.backupNowButton),\n      ),\n    );\n  }\n}\n\nclass _LoginLanguageSwitch extends ConsumerWidget {', None),
]


def apply_one(text, kind, start, end, new, check):
    """Returns (new_text, status) where status is OK, SKIP or an error."""
    if new and new in text:
        return text, "SKIP"
    if kind == "exact":
        n = text.count(start)
        if n != 1:
            return text, f"FAIL: anchor found {n} times (need 1)"
        return text.replace(start, new, 1), "OK"
    i = text.find(start)
    if i < 0:
        return (text, "SKIP") if not new else (text, "FAIL: start marker not found")
    j = text.find(end, i + len(start))
    if j < 0:
        return text, "FAIL: end marker not found"
    if text.count(start) != 1:
        return text, "FAIL: start marker not unique"
    if check == "one_member":
        members = re.findall(
            r"^  (?:Future|Widget|void|static|String|bool|@override)\b",
            text[i:j],
            re.M,
        )
        if len(members) != 1:
            return text, f"FAIL: expected 1 class member in removed region, found {len(members)}"
    return text[:i] + new + text[j:], "OK"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    texts: dict[str, str] = {}
    ok = True
    for kind, path, desc, start, end, new, check in PATCHES:
        p = Path(path)
        if not p.exists():
            print(f"[FAIL] {desc}: {path} not found (run from repo root)")
            ok = False
            continue
        text = texts.setdefault(path, p.read_text(encoding="utf-8"))
        text, status = apply_one(text, kind, start, end, new, check)
        texts[path] = text
        tag = "[ OK ]" if status == "OK" else "[SKIP]" if status == "SKIP" else "[FAIL]"
        extra = "" if status in ("OK", "SKIP") else " " + status
        print(f"{tag} {desc} ({path}){extra}")
        if status.startswith("FAIL"):
            ok = False

    if not ok:
        print("Nothing written.")
        return 1
    if args.dry_run:
        print("Dry run: nothing written.")
        return 0
    for path, text in texts.items():
        Path(path).write_text(text, encoding="utf-8")
    print("Done. Now run: flutter analyze")
    return 0


if __name__ == "__main__":
    sys.exit(main())