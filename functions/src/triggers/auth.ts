import { onCall } from 'firebase-functions/v2/https';
import { db, storage, userRef } from '../lib/admin.js';
import { callableOptions, requireUid } from '../flows/common.js';

/** Deletes every document and file of the caller (F-DAT-3). The client then deletes the Auth user. */
export const deleteMyData = onCall({ ...callableOptions, timeoutSeconds: 540 }, async (req) => {
  const uid = requireUid(req);
  await db.recursiveDelete(userRef(uid));
  await storage.bucket().deleteFiles({ prefix: `users/${uid}/` });
  return { ok: true };
});
