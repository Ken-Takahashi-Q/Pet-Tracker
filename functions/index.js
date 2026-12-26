const { onSchedule } = require('firebase-functions/v2/scheduler');
const logger = require('firebase-functions/logger');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue, Timestamp } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');

initializeApp({ storageBucket: 'pet-tracker-hb-2026.firebasestorage.app' });

// true = only log who would be erased. Set to false once the log looks right.
const DRY_RUN = false;
const GRACE_DAYS = 30;

async function findUser(uid) {
  try {
    return await getAuth().getUser(uid);
  } catch (e) {
    if (e.code === 'auth/user-not-found') return null;
    throw e;
  }
}

async function leaveHome(db, invite, uid) {
  const { ownerUserId, householdId } = invite.data();
  await invite.ref.update({
    memberIds: FieldValue.arrayRemove(uid),
    [`memberNames.${uid}`]: FieldValue.delete(),
    updatedAt: FieldValue.serverTimestamp(),
  });
  const home = db.doc(`users/${ownerUserId}/households/${householdId}`);
  if ((await home.get()).exists) {
    await home.update({
      memberIds: FieldValue.arrayRemove(uid),
      syncedAt: FieldValue.serverTimestamp(),
    });
  }
}

async function erase(db, uid) {
  const invites = db.collection('householdInvites');

  const owned = await invites.where('ownerUserId', '==', uid).get();
  for (const invite of owned.docs) await db.recursiveDelete(invite.ref);

  const joined = await invites.where('memberIds', 'array-contains', uid).get();
  for (const invite of joined.docs) {
    if (invite.data().ownerUserId !== uid) await leaveHome(db, invite, uid);
  }

  const requests = await db
    .collectionGroup('requests')
    .where('requesterUserId', '==', uid)
    .get();
  for (const request of requests.docs) await request.ref.delete();

  await getStorage().bucket().deleteFiles({ prefix: `users/${uid}/` });
  await db.recursiveDelete(db.doc(`users/${uid}`));
  if (await findUser(uid)) await getAuth().deleteUser(uid);
}

exports.eraseDeletedAccounts = onSchedule(
  {
    schedule: 'every day 03:00',
    timeZone: 'Asia/Bangkok',
    region: 'asia-southeast1',
    timeoutSeconds: 540,
    maxInstances: 1,
  },
  async () => {
    const db = getFirestore();
    const cutoff = Timestamp.fromMillis(Date.now() - GRACE_DAYS * 86400000);
    const due = await db
      .collection('accountDeletions')
      .where('requestedAt', '<=', cutoff)
      .get();

    let failures = 0;
    for (const marker of due.docs) {
      const uid = marker.id;
      try {
        // The user may have restored the account since the query ran.
        const fresh = await marker.ref.get();
        if (!fresh.exists || fresh.data().requestedAt > cutoff) continue;

        // The app can fail to remove the marker on sign-in, so check Auth too.
        const user = await findUser(uid);
        const lastSignIn = Date.parse(user?.metadata.lastSignInTime ?? '');
        if (lastSignIn > fresh.data().requestedAt.toMillis()) {
          logger.info('Signed in again, keeping account', { uid });
          if (!DRY_RUN) await marker.ref.delete();
          continue;
        }

        if (DRY_RUN) {
          logger.info('DRY RUN: would erase', { uid });
          continue;
        }
        await erase(db, uid);
        await marker.ref.delete(); // last, so a failed run is retried
        logger.info('Erased account', { uid });
      } catch (error) {
        failures++;
        logger.error('Erase failed', { uid, error: String(error) });
      }
    }
    if (failures) throw new Error(`${failures} account(s) failed to erase`);
  },
);
