#!/usr/bin/env python3
"""
Pet-Tracker fix patch (run AFTER apply_all.py):

  - Manual "Back up now" now writes documents one by one with createdBy set to
    the signed-in account, so records created under another account are no
    longer rejected by the Firestore rules (which sank the whole batch), and
    any document that still fails is named in the backup status error.
  - Adds a divider line under the "Back up now" button.

Usage (repo root):
  python apply_fix.py --dry-run
  python apply_fix.py
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

# (kind, file, description, start/anchor, end, new, check)
PATCHES = [
    ('exact', 'lib/data/remote/firestore_sync_service.dart', 'Add per-document writer', '  static bool _isOversizedInlineMedia(String? ref) {', None, "  /// Manual backup path: writes each document on its own so one rejected\n  /// document (for example by security rules) cannot sink a whole batch, and\n  /// reports exactly which documents failed.\n  static Future<void> _writeEachReportingFailures(\n    List<\n      ({\n        DocumentReference<Map<String, dynamic>> ref,\n        Map<String, dynamic> data,\n        bool merge,\n      })\n    >\n    writes,\n  ) async {\n    final failures = <String>[];\n    for (var i = 0; i < writes.length; i += 10) {\n      await Future.wait(\n        writes.skip(i).take(10).map((w) async {\n          try {\n            final future = w.merge\n                ? w.ref.set(w.data, SetOptions(merge: true))\n                : w.ref.set(w.data);\n            await future.timeout(const Duration(seconds: 15));\n          } on FirebaseException catch (e) {\n            failures.add('${w.ref.path} [${e.code}]');\n          } on TimeoutException {\n            failures.add('${w.ref.path} [timeout]');\n          }\n        }),\n      );\n    }\n    if (failures.isNotEmpty) {\n      throw StateError(\n        '${failures.length} of ${writes.length} documents could not be '\n        'saved. First: ${failures.first}',\n      );\n    }\n  }\n\n  static bool _isOversizedInlineMedia(String? ref) {", None),
    ('exact', 'lib/data/remote/firestore_sync_service.dart', 'Use per-document writer for manual backup', '      if (writes.isEmpty) {\n        if (throwOnError) {\n          await fs.waitForPendingWrites().timeout(const Duration(seconds: 10));\n        }\n        return;\n      }\n', None, "      if (writes.isEmpty) {\n        if (throwOnError) {\n          await fs.waitForPendingWrites().timeout(const Duration(seconds: 10));\n        }\n        return;\n      }\n      if (includeAllOwners) {\n        // Records created under another account must carry this account as\n        // creator, or the security rules reject them (createdBy must be this\n        // user's uid).\n        for (final w in writes) {\n          if (w.data.containsKey('createdBy')) w.data['createdBy'] = userId;\n        }\n        await _writeEachReportingFailures(writes);\n        return;\n      }\n", None),
    ('exact', 'lib/data/remote/firestore_sync_service.dart', 'Longer backup timeout', '.timeout(const Duration(seconds: 25));', None, '.timeout(const Duration(seconds: 120));', None),
    ('exact', 'lib/features/auth/auth_screen.dart', 'Divider under Back up now button', '                  _BackupButton(enabled: !auth.isLoading),\n                  const SizedBox(height: 8),\n', None, '                  _BackupButton(enabled: !auth.isLoading),\n                  Divider(\n                    height: 28,\n                    thickness: 1,\n                    color: subtextColor.withValues(alpha: 0.25),\n                  ),\n', None),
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