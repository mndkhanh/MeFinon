import { beforeUserCreated } from 'firebase-functions/v2/identity';
import { HttpsError } from 'firebase-functions/v2/https';
import { onCall } from 'firebase-functions/v2/https';
import { db, storage, userRef } from '../lib/admin.js';
import { allowedEmail, callableOptions, REGION, requireUid } from '../flows/common.js';

/**
 * Owner allow-list (spec §7). Blocks sign-up for anyone not in OWNER_EMAILS.
 * Requires Firebase Authentication with Identity Platform (free tier is enough).
 */
export const beforeCreate = beforeUserCreated({ region: REGION }, (event) => {
  if (!allowedEmail(event.data?.email)) {
    throw new HttpsError('permission-denied', 'This MeFinon instance is private.');
  }
});

/** Deletes every document and file of the caller (F-DAT-3). The client then deletes the Auth user. */
export const deleteMyData = onCall({ ...callableOptions, timeoutSeconds: 540 }, async (req) => {
  const uid = requireUid(req);
  await db.recursiveDelete(userRef(uid));
  await storage.bucket().deleteFiles({ prefix: `users/${uid}/` });
  return { ok: true };
});
