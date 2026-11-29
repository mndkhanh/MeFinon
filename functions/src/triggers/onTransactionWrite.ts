import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { onCall } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { db, userRef } from '../lib/admin.js';
import { contribution, crossedThresholds, mergeContributions, txFromDoc, type Contribution } from '../lib/stats.js';
import { callableOptions, REGION, requireUid } from '../flows/common.js';
import { notifyUser } from '../lib/notify.js';

async function userTimezone(uid: string): Promise<string> {
  const u = await userRef(uid).get();
  return (u.data()?.timezone as string) ?? 'Asia/Ho_Chi_Minh';
}

async function accountCurrencies(uid: string): Promise<Map<string, string>> {
  const snap = await userRef(uid).collection('accounts').get();
  return new Map(snap.docs.map((d) => [d.id, d.data().currency as string]));
}

/**
 * Keeps monthlyStats and cached account balances in sync with transactions (spec §5).
 * Applies (after − before) as atomic increments; idempotent per event id, because
 * Firestore triggers are at-least-once.
 */
export const onTransactionWrite = onDocumentWritten(
  { document: 'users/{uid}/transactions/{txId}', region: REGION },
  async (event) => {
    const { uid } = event.params;
    const before = event.data?.before.exists ? event.data.before.data() : undefined;
    const after = event.data?.after.exists ? event.data.after.data() : undefined;
    if (!before && !after) return;

    const [tz, currencies] = await Promise.all([userTimezone(uid), accountCurrencies(uid)]);
    const cur = (id: string) => currencies.get(id);
    const parts: Contribution[] = [];
    if (before) parts.push(contribution(txFromDoc(before), tz, cur, -1));
    if (after) parts.push(contribution(txFromDoc(after), tz, cur, 1));
    const { months, accounts } = mergeContributions(parts);

    const eventRef = userRef(uid).collection('_events').doc(event.id);
    const beforeSpend = new Map<string, Record<string, number>>();

    const applied = await db.runTransaction(async (t) => {
      const seen = await t.get(eventRef);
      if (seen.exists) return false;
      const statRefs = [...months.keys()].map((m) => userRef(uid).collection('monthlyStats').doc(m));
      const statSnaps = statRefs.length ? await t.getAll(...statRefs) : [];
      statSnaps.forEach((s) => beforeSpend.set(s.id, (s.data()?.byCategory as Record<string, number>) ?? {}));

      for (const [month, m] of months) {
        const update: Record<string, unknown> = {
          month,
          incomeMinor: FieldValue.increment(m.incomeMinor),
          expenseMinor: FieldValue.increment(m.expenseMinor),
          txCount: FieldValue.increment(m.txCount),
          updatedAt: FieldValue.serverTimestamp(),
        };
        const byCategory: Record<string, FieldValue> = {};
        for (const [k, v] of Object.entries(m.byCategory)) if (v) byCategory[k] = FieldValue.increment(v);
        const incomeByCategory: Record<string, FieldValue> = {};
        for (const [k, v] of Object.entries(m.incomeByCategory)) if (v) incomeByCategory[k] = FieldValue.increment(v);
        update.byCategory = byCategory;
        update.incomeByCategory = incomeByCategory;
        t.set(userRef(uid).collection('monthlyStats').doc(month), update, { merge: true });
      }
      for (const [accountId, delta] of Object.entries(accounts)) {
        if (!delta || !currencies.has(accountId)) continue;
        t.update(userRef(uid).collection('accounts').doc(accountId), { balanceMinor: FieldValue.increment(delta) });
      }
      t.set(eventRef, { at: FieldValue.serverTimestamp(), expireAt: Timestamp.fromMillis(Date.now() + 7 * 86400000) });
      return true;
    });

    if (applied) await checkBudgets(uid, months, beforeSpend);
  },
);

async function checkBudgets(
  uid: string,
  months: Map<string, { byCategory: Record<string, number> }>,
  beforeSpend: Map<string, Record<string, number>>,
): Promise<void> {
  const budgets = await userRef(uid).collection('budgets').get();
  if (budgets.empty) return;
  for (const [month, m] of months) {
    for (const b of budgets.docs) {
      const budget = b.data();
      const delta = m.byCategory[budget.categoryId] ?? 0;
      if (delta <= 0) continue;
      const prev = beforeSpend.get(month)?.[budget.categoryId] ?? 0;
      const thresholds: number[] = budget.alertThresholds ?? [0.8, 1.0];
      const crossed = crossedThresholds(prev, prev + delta, budget.amountMinor, thresholds);
      if (!crossed.length) continue;
      const top = Math.max(...crossed);
      const cat = await userRef(uid).collection('categories').doc(budget.categoryId).get();
      const name = (cat.data()?.name as string) ?? 'A category';
      const pct = Math.round(((prev + delta) / budget.amountMinor) * 100);
      const insightId = `budget-${month}-${budget.categoryId}-${Math.round(top * 100)}`;
      const title = top >= 1 ? `${name} budget exceeded` : `${name} budget at ${pct}%`;
      const body = `You've spent ${pct}% of your ${name} budget for ${month}.`;
      await userRef(uid).collection('insights').doc(insightId).set({
        kind: 'budget',
        title,
        body,
        data: { month, categoryId: budget.categoryId, spentMinor: prev + delta, budgetMinor: budget.amountMinor, threshold: top },
        createdAt: FieldValue.serverTimestamp(),
      });
      await notifyUser(uid, title, body, { route: '/budgets' });
    }
  }
}

/**
 * Rebuilds monthlyStats and account balances from scratch. Safety net if aggregates ever drift
 * (e.g. data imported before functions were deployed). Exposed in Settings → "Recalculate".
 */
export const recomputeStats = onCall({ ...callableOptions, timeoutSeconds: 300 }, async (req) => {
  const uid = requireUid(req);
  return rebuildStats(uid);
});

export async function rebuildStats(uid: string): Promise<{ months: number; accounts: number; transactions: number }> {
  const [tz, currencies, txs, accts, oldStats] = await Promise.all([
    userTimezone(uid),
    accountCurrencies(uid),
    userRef(uid).collection('transactions').get(),
    userRef(uid).collection('accounts').get(),
    userRef(uid).collection('monthlyStats').get(),
  ]);
  const cur = (id: string) => currencies.get(id);
  const { months, accounts } = mergeContributions(txs.docs.map((d) => contribution(txFromDoc(d.data()), tz, cur, 1)));

  const writer = db.bulkWriter();
  for (const s of oldStats.docs) if (!months.has(s.id)) writer.delete(s.ref);
  for (const [month, m] of months) {
    writer.set(userRef(uid).collection('monthlyStats').doc(month), { month, ...m, updatedAt: FieldValue.serverTimestamp() });
  }
  for (const a of accts.docs) {
    const opening = (a.data().openingBalanceMinor as number) ?? 0;
    writer.update(a.ref, { balanceMinor: opening + (accounts[a.id] ?? 0) });
  }
  await writer.close();
  return { months: months.size, accounts: accts.size, transactions: txs.size };
}
