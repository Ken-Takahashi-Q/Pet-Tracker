#!/usr/bin/env python3
"""
Pet-Tracker fix 3 (run AFTER apply_fix2.py).

Bug in the earlier backup patch: it stamped createdBy = this account on EVERY
record. Records created by another member of your household (valid, written
by their own app) must keep their creator, and the rules forbid changing a
creator once set (createdByNotDowngraded), so those documents were rejected.

Now: a household found under another account is claimed by this account;
other records are written as-is, and only if the rules reject that are they
written again with this account as creator.

Usage (repo root):
  python apply_fix3.py --dry-run
  python apply_fix3.py
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

# (kind, file, description, start/anchor, end, new, check)
PATCHES = [
    ('exact', 'lib/data/remote/firestore_sync_service.dart', 'Backup: claim households only, keep record creators', "      if (includeAllOwners) {\n        // Records created under another account must carry this account as\n        // creator, or the security rules reject them (createdBy must be this\n        // user's uid).\n        for (final w in writes) {\n          if (w.data.containsKey('createdBy')) w.data['createdBy'] = userId;\n        }\n        if (perDocument) {\n          await _writeEachReportingFailures(writes);\n          return;\n        }\n      }\n", None, "      if (includeAllOwners) {\n        // A household found under another account is claimed by this account:\n        // the rules require a household's createdBy to be its owner. Other\n        // records keep their creator (members create records too); see\n        // _writeEachReportingFailures for the fallback.\n        for (final w in writes) {\n          if (w.ref.parent.id == 'households' &&\n              w.data.containsKey('createdBy')) {\n            w.data['createdBy'] = userId;\n          }\n        }\n        if (perDocument) {\n          await _writeEachReportingFailures(writes, userId);\n          return;\n        }\n      }\n", None),
    ('range', 'lib/data/remote/firestore_sync_service.dart', 'Backup: retry with this account as creator only if rules reject', '  /// Manual backup path: writes each document on its own', '  static bool _isOversizedInlineMedia(String? ref) {', "  /// Manual backup path: writes each document on its own so one rejected\n  /// document (for example by security rules) cannot sink a whole batch, and\n  /// reports exactly which documents failed. A record whose createdBy is\n  /// another account is written as-is first (members legitimately create\n  /// records); only if the rules reject that is it written again with\n  /// [userId] as creator.\n  static Future<void> _writeEachReportingFailures(\n    List<\n      ({\n        DocumentReference<Map<String, dynamic>> ref,\n        Map<String, dynamic> data,\n        bool merge,\n      })\n    >\n    writes,\n    String userId,\n  ) async {\n    Future<void> write(\n      DocumentReference<Map<String, dynamic>> ref,\n      Map<String, dynamic> data,\n      bool merge,\n    ) {\n      final future = merge\n          ? ref.set(data, SetOptions(merge: true))\n          : ref.set(data);\n      return future.timeout(const Duration(seconds: 15));\n    }\n\n    final failures = <String>[];\n    for (var i = 0; i < writes.length; i += 10) {\n      await Future.wait(\n        writes.skip(i).take(10).map((w) async {\n          try {\n            try {\n              await write(w.ref, w.data, w.merge);\n            } on FirebaseException catch (e) {\n              final creator = w.data['createdBy'];\n              if (e.code != 'permission-denied' ||\n                  creator is! String ||\n                  creator == userId) {\n                rethrow;\n              }\n              await write(w.ref, {...w.data, 'createdBy': userId}, w.merge);\n            }\n          } on FirebaseException catch (e) {\n            failures.add('${w.ref.path} [${e.code}]');\n          } on TimeoutException {\n            failures.add('${w.ref.path} [timeout]');\n          }\n        }),\n      );\n    }\n    if (failures.isNotEmpty) {\n      throw StateError(\n        '${failures.length} of ${writes.length} documents could not be '\n        'saved. First: ${failures.first}',\n      );\n    }\n  }\n\n", None),
]


def apply_one(text, kind, start, end, new, check):
    """Returns (new_text, status) where status is OK, SKIP or an error."""
    if new and new in text:
        return text, "SKIP"
    if kind == "exact":
        n = text.count(start)
        if n == 0 and not new:
            return text, "SKIP"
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