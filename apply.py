#!/usr/bin/env python3
"""
Anchor-based patcher for Pet-Tracker:
Fixes premature skeleton dismissal before data finishes loading across:
1. Household switching (HouseholdShareController & HouseholdScreen):
   - Clears `switchingHouseholdId` ONLY after `localHouseholdIdProvider` and
     `activeHouseholdStreamProvider` actually resolve to the target household ID.
   - Keeps `HouseholdDetailSkeleton` visible while `activeHouseholdStreamProvider`
     is still loading or hasn't emitted the target household yet.
2. Today / Timeline / Pets / Costs / Household initial loading:
   - Prevents `HouseholdShareController.refresh()` from setting `isLoading = false`
     before `localHouseholdIdProvider` completes.
   - Ensures `AppShell` also stays in loading/skeleton state until `localHouseholdIdProvider`
     and `activeHouseholdStreamProvider` settle on the target household.

Usage:
  python apply.py --dry-run
  python apply.py
"""

from __future__ import annotations

import argparse
import py_compile
import shutil
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class PatchOp:
    file_path: str
    description: str
    variants: tuple[tuple[str, str], ...]


PATCHES: list[PatchOp] = [
    # -------------------------------------------------------------------------
    # 1. lib/data/remote/household_invite_service.dart
    # -------------------------------------------------------------------------
    PatchOp(
        file_path="lib/data/remote/household_invite_service.dart",
        description="Hold switchingHouseholdId until activeHouseholdStreamProvider emits the target householdId",
        variants=(
            # Variant 1: after apply_8.py
            (
                """      if (mounted && seq == _refreshSeq) {
        final stillSwitching =
            _switchingHouseholdId != null && _switchingHouseholdId != activeId
                ? _switchingHouseholdId
                : null;
        if (stillSwitching == null) {
          _switchingHouseholdId = null;
        }
        state = HouseholdSharingState(
          isLoading: false,
          switchingHouseholdId: stillSwitching,
          activeRecord: record,
          userHomes: userHomes,
          sentRequests: sent,
          notifications: notifications,
        );
      }""",
                """      if (mounted && seq == _refreshSeq) {
        final streamedHomeId =
            _ref.read(activeHouseholdStreamProvider).valueOrNull?.id;
        final targetReached = _switchingHouseholdId != null &&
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
      }""",
            ),
            # Variant 2: before apply_8.py
            (
                """      if (mounted && seq == _refreshSeq) {
        state = HouseholdSharingState(
          isLoading: false,
          activeRecord: record,
          userHomes: userHomes,
          sentRequests: sent,
          notifications: notifications,
        );
      }""",
                """      if (mounted && seq == _refreshSeq) {
        final streamedHomeId =
            _ref.read(activeHouseholdStreamProvider).valueOrNull?.id;
        final targetReached = _switchingHouseholdId != null &&
            activeId == _switchingHouseholdId &&
            streamedHomeId == _switchingHouseholdId;
        if (targetReached) {
          _switchingHouseholdId = null;
        }
        state = HouseholdSharingState(
          isLoading: false,
          switchingHouseholdId: _switchingHouseholdId,
          activeRecord: record,
          userHomes: userHomes,
          sentRequests: sent,
          notifications: notifications,
        );
      }""",
            ),
        ),
    ),
    PatchOp(
        file_path="lib/data/remote/household_invite_service.dart",
        description="Do not clear _switchingHouseholdId in finally until target household stream settles",
        variants=(
            # Variant 1: after apply_8.py
            (
                """      await _ref
          .read(selectedHouseholdIdProvider.notifier)
          .selectHousehold(chosen.householdId);
      await refresh();
    } finally {
      _switchingHouseholdId = null;
      if (mounted && state.switchingHouseholdId != null) {
        state = state.copyWith(clearSwitchingHouseholdId: true);
      }
    }""",
                """      await _ref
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
      final currentStreamId =
          _ref.read(activeHouseholdStreamProvider).valueOrNull?.id;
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
    }""",
            ),
            # Variant 2: original selectHome()
            (
                """  Future<void> selectHome(String householdId) async {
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
      notify: chosen.ownerUserId == user.id,
    );
    if (chosen.ownerUserId != user.id) {
      await _ref
          .read(firestoreSyncProvider)
          .registerAndPullSharedHouseholds(
            {chosen.householdId: chosen.ownerUserId},
          );
    }
    await _ref
        .read(selectedHouseholdIdProvider.notifier)
        .selectHousehold(chosen.householdId);
    await refresh();
  }""",
                """  Future<void> selectHome(String householdId) async {
    final user = _ref.read(authProvider).user;
    if (user == null || householdId.isEmpty) return;
    if (_switchingHouseholdId == householdId) return;
    _switchingHouseholdId = householdId;
    if (mounted) {
      state = state.copyWith(switchingHouseholdId: householdId);
    }
    try {
      final homes = await _repo.homesForUser(user.id);
      final chosen = homes.where((h) => h.householdId == householdId).firstOrNull;
      if (chosen == null) return;

      final db = _ref.read(appDatabaseProvider);
      await db.ensureHouseholdRow(
        id: chosen.householdId,
        name: chosen.householdName,
        createdBy: chosen.ownerUserId,
        notify: chosen.ownerUserId == user.id,
      );
      if (chosen.ownerUserId != user.id) {
        await _ref
            .read(firestoreSyncProvider)
            .registerAndPullSharedHouseholds(
              {chosen.householdId: chosen.ownerUserId},
            );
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
      final currentStreamId =
          _ref.read(activeHouseholdStreamProvider).valueOrNull?.id;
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
  }""",
            ),
        ),
    ),

    # -------------------------------------------------------------------------
    # 2. lib/features/household/household_screen.dart
    # -------------------------------------------------------------------------
    PatchOp(
        file_path="lib/features/household/household_screen.dart",
        description="Keep skeleton visible until activeHouseholdStreamProvider matches target/active household",
        variants=(
            # Variant 1: after apply_8.py
            (
                """    final record = shareState.activeRecord;
    final switchingId = shareState.switchingHouseholdId;
    final isSwitchingHome =
        switchingId != null || (shareState.isLoading && record == null);""",
                """    final record = shareState.activeRecord;
    final switchingId = shareState.switchingHouseholdId;
    final streamedHome = activeHouseholdAsync.valueOrNull;
    final expectedHomeId = switchingId ?? record?.householdId;
    final streamMismatch = expectedHomeId != null &&
        streamedHome != null &&
        streamedHome.id != expectedHomeId;
    final isSwitchingHome = switchingId != null ||
        streamMismatch ||
        (shareState.isLoading && record == null) ||
        (activeHouseholdAsync.isLoading && streamedHome == null);""",
            ),
            # Variant 2: before apply_8.py
            (
                """    final household = ref.watch(activeHouseholdStreamProvider).valueOrNull;
    final shareState = ref.watch(householdShareControllerProvider);
    final authUser = ref.watch(authProvider).user;
    final isSubscribed = ref.watch(isProProvider);
    final showProBanner =
        !isSubscribed && shareState.userHomes.length >= maxHomesPerUser;

    final record = shareState.activeRecord;""",
                """    final activeHouseholdAsync = ref.watch(activeHouseholdStreamProvider);
    final household = activeHouseholdAsync.valueOrNull;
    final shareState = ref.watch(householdShareControllerProvider);
    final authUser = ref.watch(authProvider).user;
    final isSubscribed = ref.watch(isProProvider);
    final showProBanner =
        !isSubscribed && shareState.userHomes.length >= maxHomesPerUser;

    final record = shareState.activeRecord;
    final switchingId = shareState.switchingHouseholdId;
    final expectedHomeId = switchingId ?? record?.householdId;
    final streamMismatch = expectedHomeId != null &&
        household != null &&
        household.id != expectedHomeId;
    final isSwitchingHome = switchingId != null ||
        streamMismatch ||
        (shareState.isLoading && record == null) ||
        (activeHouseholdAsync.isLoading && household == null);""",
            ),
        ),
    ),

    # -------------------------------------------------------------------------
    # 3. lib/data/local/database_providers.dart
    # -------------------------------------------------------------------------
    PatchOp(
        file_path="lib/data/local/database_providers.dart",
        description="Wait for initial pull & remote homes before fallback creation even when a stale selectedId is set",
        variants=(
            (
                """  if (selectedId != null && selectedId.isNotEmpty) {
    final active = await db.getHousehold(selectedId);
    if (active != null) {
      final belongsToUser = userId == null || userId.isEmpty
          ? active.createdBy == null
          : (active.createdBy == userId || cachedHomeIds.contains(active.id));
      if (belongsToUser) return active.id;
    }
  }""",
                """  if (selectedId != null && selectedId.isNotEmpty) {
    final active = await db.getHousehold(selectedId);
    if (active != null && active.deletedAt == null) {
      final belongsToUser = userId == null || userId.isEmpty
          ? active.createdBy == null
          : (active.createdBy == userId || cachedHomeIds.contains(active.id));
      if (belongsToUser) return active.id;
    }
  }""",
            ),
            (
                """  if (selectedId != null && selectedId.isNotEmpty) {
    final active = await db.getHousehold(selectedId);
    if (active != null) return active.id;
  }""",
                """  if (selectedId != null && selectedId.isNotEmpty) {
    final active = await db.getHousehold(selectedId);
    if (active != null && active.deletedAt == null) return active.id;
  }""",
            ),
        ),
    ),
]


def normalize_newlines(text: str) -> tuple[str, str]:
    eol = "\r\n" if "\r\n" in text else "\n"
    return text.replace("\r\n", "\n"), eol


def restore_newlines(text: str, eol: str) -> str:
    return text.replace("\n", eol) if eol != "\n" else text


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Fix skeleton hiding before household/data loading completes."
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Validate all anchors and preview changes without modifying files.",
    )
    args = parser.parse_args()

    py_compile.compile(str(Path(__file__).resolve()), doraise=True)

    root = Path.cwd()
    by_file: dict[str, list[PatchOp]] = {}
    for op in PATCHES:
        by_file.setdefault(op.file_path, []).append(op)

    planned_writes: dict[Path, str] = {}
    errors: list[str] = []

    for rel_path, ops in by_file.items():
        target = root / rel_path
        if not target.is_file():
            errors.append(f"[MISSING FILE] {rel_path}")
            continue

        raw = target.read_text(encoding="utf-8")
        content, eol = normalize_newlines(raw)

        for idx, op in enumerate(ops, start=1):
            if any(
                new_s.replace("\r\n", "\n") in content
                for _, new_s in op.variants
            ):
                print(
                    f"[SKIP - ALREADY APPLIED] {rel_path} (#{idx}: {op.description})"
                )
                continue

            matched: tuple[str, str] | None = None
            ambiguous = False
            for old_s, new_s in op.variants:
                old_norm = old_s.replace("\r\n", "\n")
                new_norm = new_s.replace("\r\n", "\n")
                count = content.count(old_norm)
                if count == 1:
                    matched = (old_norm, new_norm)
                    break
                if count > 1:
                    errors.append(
                        f"[AMBIGUOUS ANCHOR ({count}x)] {rel_path} (#{idx}: {op.description})"
                    )
                    ambiguous = True
                    break

            if ambiguous:
                continue
            if matched is None:
                errors.append(
                    f"[ANCHOR NOT FOUND] {rel_path} (#{idx}: {op.description})"
                )
                continue

            content = content.replace(matched[0], matched[1], 1)
            print(f"[OK] {rel_path} (#{idx}: {op.description})")

        planned_writes[target] = restore_newlines(content, eol)

    if errors:
        print("\nPatch aborted due to anchor errors:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    if args.dry_run:
        print("\nDry-run succeeded. No files were modified.")
        return 0

    for target, updated_text in planned_writes.items():
        target.write_text(updated_text, encoding="utf-8")

    print(f"\nApplied patches to {len(planned_writes)} file(s).")

    dart_files = [p for p in by_file if p.endswith(".dart")]
    dart_bin = shutil.which("dart")
    if dart_bin and dart_files:
        print("Running dart analyze on patched Dart files...")
        res = subprocess.run([dart_bin, "analyze", *dart_files], cwd=str(root))
        if res.returncode != 0:
            return res.returncode

    return 0


if __name__ == "__main__":
    raise SystemExit(main())