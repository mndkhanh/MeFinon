import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { db, userRef } from '../lib/admin.js';
import { REGION } from '../flows/common.js';

/**
 * Cached balance = openingBalance + transaction deltas. Transaction deltas are applied by
 * onTransactionWrite; this applies the opening balance (and later edits to it) as increments.
 */
export const onAccountWrite = onDocumentWritten(
  { document: 'users/{uid}/accounts/{accountId}', region: REGION },
  async (event) => {
    const { uid } = event.params;
    const before = event.data?.before.exists ? event.data.before.data() : undefined;
    const after = event.data?.after.exists ? event.data.after.data() : undefined;
    if (!after) return; // deleted
    const delta = ((after.openingBalanceMinor as number) ?? 0) - ((before?.openingBalanceMinor as number) ?? 0);
    if (!delta) return;
    const eventRef = userRef(uid).collection('_events').doc(event.id);
    await db.runTransaction(async (t) => {
      if ((await t.get(eventRef)).exists) return;
      t.update(event.data!.after.ref, { balanceMinor: FieldValue.increment(delta) });
      t.set(eventRef, { at: FieldValue.serverTimestamp(), expireAt: Timestamp.fromMillis(Date.now() + 7 * 86400000) });
    });
  },
);
