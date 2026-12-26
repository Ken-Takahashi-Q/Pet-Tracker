"""Erase accounts whose 30-day deletion grace period has passed.

Dry run by default; pass --apply to delete.
Credentials: GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json
The repo is public, so never print UIDs, emails or exception messages.
"""

import argparse
import sys
from datetime import datetime, timedelta, timezone

import firebase_admin
from firebase_admin import auth, firestore
from google.cloud.firestore_v1 import DELETE_FIELD, ArrayRemove

GRACE_DAYS = 30  # keep in sync with deletionGraceDays in auth_provider.dart


def signed_in_after(uid, requested_at):
    try:
        user = auth.get_user(uid)
    except auth.UserNotFoundError:
        return False
    last_ms = user.user_metadata.last_sign_in_timestamp
    return bool(last_ms) and last_ms / 1000 > requested_at.timestamp()


def purge(db, uid):
    for invite in db.collection("householdInvites").stream():
        data = invite.to_dict() or {}
        owner = data.get("ownerUserId")
        if owner == uid:
            db.recursive_delete(invite.reference)
            continue
        invite.reference.collection("requests").document(uid).delete()
        if uid not in data.get("memberIds", []):
            continue
        invite.reference.update({
            "memberIds": ArrayRemove([uid]),
            db.field_path("memberNames", uid): DELETE_FIELD,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        })
        household = (
            db.collection("users").document(owner)
            .collection("households").document(data.get("householdId"))
        )
        if household.get().exists:
            household.update({
                "memberIds": ArrayRemove([uid]),
                "updatedAt": firestore.SERVER_TIMESTAMP,
            })

    # Households, pets, events, reminders, preferences and inline photos.
    db.recursive_delete(db.collection("users").document(uid))
    try:
        auth.delete_user(uid)
    except auth.UserNotFoundError:
        pass


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()

    firebase_admin.initialize_app()
    db = firestore.client()
    cutoff = datetime.now(timezone.utc) - timedelta(days=GRACE_DAYS)

    due = done = skipped = failed = 0
    for marker in db.collection("accountDeletions").stream():
        requested_at = (marker.to_dict() or {}).get("requestedAt")
        if requested_at is None or requested_at > cutoff:
            continue
        due += 1
        try:
            # Re-check right before erasing: the user may have cancelled.
            if not marker.reference.get().exists:
                skipped += 1
                continue
            if signed_in_after(marker.id, requested_at):
                skipped += 1
                continue
            if args.apply:
                purge(db, marker.id)
                marker.reference.delete()  # last, so a failure is retried
                done += 1
        except Exception as error:  # continue with the other accounts
            failed += 1
            print(f"purge failed: {type(error).__name__}")

    mode = "apply" if args.apply else "dry-run"
    print(f"{mode}: due={due} deleted={done} skipped={skipped} failed={failed}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
