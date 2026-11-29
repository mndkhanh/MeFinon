/**
 * End-to-end test against the full Emulator Suite with the deterministic fake model:
 *   npm run test:e2e
 * Covers triggers (balances, monthly stats, budget alerts), idempotent rebuild, and every callable.
 */
import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { deleteApp, initializeApp, type App } from 'firebase-admin/app';
import { getFirestore, Timestamp, type Firestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

const PROJECT = 'demo-mefinon-test';
const REGION = 'asia-southeast1';
const AUTH = `http://${process.env.FIREBASE_AUTH_EMULATOR_HOST ?? '127.0.0.1:9099'}`;
const FUNCTIONS = 'http://127.0.0.1:5001';

let app: App;
let db: Firestore;
let uid = '';
let idToken = '';

const user = () => db.collection('users').doc(uid);

async function waitFor<T>(what: string, fn: () => Promise<T | undefined | null | false>, timeoutMs = 20000): Promise<T> {
  const start = Date.now();
  let last: unknown;
  while (Date.now() - start < timeoutMs) {
    try {
      const v = await fn();
      if (v) return v as T;
    } catch (e) {
      last = e;
    }
    await new Promise((r) => setTimeout(r, 250));
  }
  throw new Error(`Timed out waiting for ${what}${last ? `: ${last}` : ''}`);
}

async function call<T = any>(name: string, data: unknown = {}): Promise<T> {
  const res = await fetch(`${FUNCTIONS}/${PROJECT}/${REGION}/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${idToken}` },
    body: JSON.stringify({ data }),
  });
  const body = (await res.json()) as { result?: T; error?: { message: string; status: string } };
  if (body.error) throw new Error(`${name}: ${body.error.status} ${body.error.message}`);
  return body.result as T;
}

async function stats(month: string) {
  return (await user().collection('monthlyStats').doc(month).get()).data() ?? {};
}

async function balance(accountId: string): Promise<number | undefined> {
  return (await user().collection('accounts').doc(accountId).get()).data()?.balanceMinor;
}

/** Waits until the account balance equals [expected] (triggers are asynchronous). */
async function expectBalance(accountId: string, expected: number) {
  await waitFor(`balance ${accountId}=${expected}`, async () => (await balance(accountId)) === expected);
}

async function expectExpense(month: string, expected: number) {
  await waitFor(`expense ${month}=${expected}`, async () => (await stats(month)).expenseMinor === expected);
}

const tx = (over: Record<string, unknown>) => ({
  type: 'expense',
  amountMinor: 99000,
  currency: 'VND',
  amountBaseMinor: 99000,
  accountId: 'cash',
  categoryId: 'food',
  merchant: null,
  merchantNormalized: null,
  occurredAt: Timestamp.fromDate(new Date('2026-11-10T03:00:00Z')),
  source: 'manual',
  ...over,
});

before(async () => {
  app = initializeApp({ projectId: PROJECT, storageBucket: `${PROJECT}.appspot.com` }, 'e2e');
  db = getFirestore(app);
  const res = await fetch(`${AUTH}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'owner@mefinon.dev', password: 'secret123', returnSecureToken: true }),
  });
  const body = (await res.json()) as { idToken: string; localId: string };
  assert.ok(body.idToken, `sign-up failed: ${JSON.stringify(body)}`);
  idToken = body.idToken;
  uid = body.localId;

  const batch = db.batch();
  batch.set(user(), { baseCurrency: 'VND', locale: 'en-US', timezone: 'Asia/Ho_Chi_Minh', onboarded: true });
  for (const [id, name, kind] of [
    ['food', 'Food & Drinks', 'expense'],
    ['transport', 'Transport', 'expense'],
    ['bills', 'Bills & Utilities', 'expense'],
    ['salary', 'Salary', 'income'],
  ]) {
    batch.set(user().collection('categories').doc(id), { name, kind, archived: false, sortOrder: 0 });
  }
  batch.set(user().collection('accounts').doc('cash'), { name: 'Cash', type: 'cash', currency: 'VND', openingBalanceMinor: 1_000_000, archived: false, sortOrder: 0 });
  batch.set(user().collection('accounts').doc('momo'), { name: 'MoMo', type: 'ewallet', currency: 'VND', openingBalanceMinor: 0, archived: false, sortOrder: 1 });
  await batch.commit();
});

after(async () => {
  await deleteApp(app);
});

test('opening balance is applied by the account trigger', async () => {
  await expectBalance('cash', 1_000_000);
});

test('expense updates monthly stats and debits the account', async () => {
  await user().collection('transactions').doc('t1').set(tx({}));
  await expectExpense('2026-11', 99000);
  await expectBalance('cash', 901000);
  const s = await stats('2026-11');
  assert.equal(s.byCategory.food, 99000);
  assert.equal(s.txCount, 1);
});

test('crossing a budget threshold creates an insight', async () => {
  await user().collection('budgets').doc('food').set({ categoryId: 'food', amountMinor: 100000, period: 'monthly', alertThresholds: [0.8, 1.0] });
  await user().collection('transactions').doc('t2').set(tx({ amountMinor: 5000, amountBaseMinor: 5000 }));
  const insight = await waitFor('budget insight', async () => {
    const d = await user().collection('insights').doc('budget-2026-11-food-100').get();
    return d.exists ? d.data() : null;
  });
  assert.equal(insight.kind, 'budget');
  assert.equal(insight.data.spentMinor, 104000);
});

test('editing amount, category and month moves the aggregates', async () => {
  await user().collection('transactions').doc('t1').set(
    tx({ amountMinor: 50000, amountBaseMinor: 50000, categoryId: 'transport', occurredAt: Timestamp.fromDate(new Date('2026-12-02T03:00:00Z')) }),
  );
  await expectExpense('2026-11', 5000);
  await expectExpense('2026-12', 50000);
  await expectBalance('cash', 1_000_000 - 5000 - 50000);
  const nov = await stats('2026-11');
  assert.equal(nov.byCategory.food, 5000);
  assert.equal(nov.txCount, 1);
  assert.equal((await stats('2026-12')).byCategory.transport, 50000);
});

test('transfers move money between accounts only', async () => {
  await user().collection('transactions').doc('t3').set(tx({ type: 'transfer', amountMinor: 200000, amountBaseMinor: 200000, toAccountId: 'momo', categoryId: null }));
  await expectBalance('momo', 200000);
  await expectBalance('cash', 1_000_000 - 55000 - 200000);
  assert.equal((await stats('2026-11')).expenseMinor, 5000);
});

test('deleting reverses the transaction', async () => {
  await user().collection('transactions').doc('t2').delete();
  await expectExpense('2026-11', 0);
  await expectBalance('cash', 1_000_000 - 50000 - 200000);
});

test('recomputeStats rebuilds the same numbers', async () => {
  await user().collection('accounts').doc('cash').update({ balanceMinor: 1 }); // simulate drift
  const r = await call<{ transactions: number }>('recomputeStats');
  assert.equal(r.transactions, 2);
  assert.equal(await balance('cash'), 750000);
  assert.equal(await balance('momo'), 200000);
  const dec = await stats('2026-12');
  assert.equal(dec.expenseMinor, 50000);
  assert.equal(dec.byCategory.transport, 50000);
});

test('parseQuickAdd returns a normalized draft', async () => {
  const r = await call('parseQuickAdd', { text: 'grab 45k' });
  assert.equal(r.draft.amountMinor, 45000);
  assert.equal(r.draft.accountId, 'cash');
  assert.equal(r.draft.categoryId, 'transport');
  assert.equal(r.model, 'mefinon/fake');
  await assert.rejects(call('parseQuickAdd', { text: '' }), /INVALID_ARGUMENT/);
});

test('quick add debts: new person is proposed, known person is resolved', async () => {
  const lend = await call('parseQuickAdd', { text: 'cho Nam mượn 500k' });
  assert.equal(lend.draft.type, 'transfer');
  assert.equal(lend.draft.amountMinor, 500000);
  assert.equal(lend.draft.accountId, 'cash');
  assert.equal(lend.draft.toAccountId, null);
  assert.deepEqual(lend.draft.newPerson, { name: 'Nam', side: 'to' });

  await user().collection('accounts').doc('nam').set({ name: 'Nam', type: 'person', currency: 'VND', openingBalanceMinor: 0, archived: false, sortOrder: 1000 });
  const repaid = await call('parseQuickAdd', { text: 'Nam trả 200k' });
  assert.equal(repaid.draft.accountId, 'nam');
  assert.equal(repaid.draft.toAccountId, 'cash');
  assert.equal(repaid.draft.newPerson, null);
});

test('lending and repayment move balances but are not income or spending', async () => {
  const before = await stats('2026-11');
  await user().collection('transactions').doc('lend').set(tx({ type: 'transfer', amountMinor: 500000, amountBaseMinor: 500000, toAccountId: 'nam', categoryId: null }));
  await user().collection('transactions').doc('repay').set(tx({ type: 'transfer', accountId: 'nam', amountMinor: 200000, amountBaseMinor: 200000, toAccountId: 'cash', categoryId: null }));
  await expectBalance('nam', 300000);
  await expectBalance('cash', 750000 - 300000);
  const after = await stats('2026-11');
  assert.equal(after.expenseMinor ?? 0, before.expenseMinor ?? 0);
  assert.equal(after.incomeMinor ?? 0, before.incomeMinor ?? 0);
});

test('extractReceipt: rule override, duplicate detection and status', async () => {
  await user().collection('merchantRules').doc('highlands-coffee').set({ categoryId: 'bills', merchant: 'Highlands Coffee', hits: 3 });
  await user().collection('transactions').doc('dup').set(
    tx({ merchant: 'Highlands Coffee', merchantNormalized: 'highlands-coffee', occurredAt: Timestamp.fromDate(new Date('2026-11-29T01:20:00Z')) }),
  );
  const path = `users/${uid}/receipts/r1.jpg`;
  await getStorage(app).bucket().file(path).save(Buffer.from([0xff, 0xd8, 0xff, 0xd9]), { contentType: 'image/jpeg' });
  await user().collection('receipts').doc('r1').set({ storagePath: path, extraPaths: [], status: 'uploaded', kind: 'receipt' });

  const r = await call('extractReceipt', { receiptId: 'r1' });
  assert.equal(r.drafts.length, 1);
  const d = r.drafts[0];
  assert.equal(d.amountMinor, 99000);
  assert.equal(d.taxMinor, 9000);
  assert.equal(d.occurredAt, '2026-11-29T01:15:00.000Z');
  assert.equal(d.categoryId, 'bills');
  assert.equal(d.categorySource, 'rule');
  assert.equal(d.accountId, 'cash');
  assert.equal(d.duplicateOfTxId, 'dup');
  const doc = (await user().collection('receipts').doc('r1').get()).data()!;
  assert.equal(doc.status, 'extracted');
  assert.equal(doc.extraction.drafts[0].amountMinor, 99000);
});

test('extractReceipt rejects paths outside the user folder', async () => {
  await user().collection('receipts').doc('evil').set({ storagePath: 'users/someone-else/x.jpg', status: 'uploaded', kind: 'receipt' });
  await assert.rejects(call('extractReceipt', { receiptId: 'evil' }), /PERMISSION_DENIED/);
  await assert.rejects(call('extractReceipt', { receiptId: 'missing' }), /NOT_FOUND/);
});

test('screenshot extraction returns several drafts mapped to the wallet', async () => {
  const path = `users/${uid}/receipts/s1.jpg`;
  await getStorage(app).bucket().file(path).save(Buffer.from([0xff, 0xd8, 0xff, 0xd9]), { contentType: 'image/jpeg' });
  await user().collection('receipts').doc('s1').set({ storagePath: path, status: 'uploaded', kind: 'screenshot' });
  const r = await call('extractReceipt', { receiptId: 's1' });
  assert.equal(r.kind, 'screenshot');
  assert.equal(r.drafts.length, 2);
  assert.deepEqual(r.drafts.map((d: any) => d.accountId), ['momo', 'momo']);
  assert.equal(r.drafts[0].categoryId, 'bills');
  assert.equal(r.drafts[1].type, 'income');
});

test('askFinances persists the conversation', async () => {
  const r = await call('askFinances', { message: 'How much did I spend?' });
  assert.ok(r.chatId);
  // The fake model called getBalances (uid-scoped) and echoed net worth: 750k cash - 99k duplicate-test expense + 200k MoMo.
  assert.match(r.reply, /net worth is 851000/);
  const msgs = await user().collection('chats').doc(r.chatId).collection('messages').orderBy('createdAt').get();
  assert.deepEqual(msgs.docs.map((m) => m.data().role), ['user', 'model']);
  const again = await call('askFinances', { message: 'And last month?', chatId: r.chatId });
  assert.equal(again.chatId, r.chatId);
  const chat = (await user().collection('chats').doc(r.chatId).get()).data()!;
  assert.equal(chat.title, 'How much did I spend?');
});

test('generateDigestNow writes a digest insight', async () => {
  const r = await call<{ insightId: string }>('generateDigestNow');
  const d = (await user().collection('insights').doc(r.insightId).get()).data()!;
  assert.equal(d.kind, 'digest');
  assert.ok(d.body.length > 0);
  assert.ok(d.data.monthEnd);
});

test('unauthenticated calls are rejected', async () => {
  const res = await fetch(`${FUNCTIONS}/${PROJECT}/${REGION}/parseQuickAdd`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ data: { text: 'x' } }),
  });
  const body = (await res.json()) as { error?: { status: string } };
  assert.equal(body.error?.status, 'UNAUTHENTICATED');
});

test('deleteMyData removes everything', async () => {
  await call('deleteMyData');
  assert.equal((await user().get()).exists, false);
  assert.equal((await user().collection('transactions').get()).size, 0);
  const [files] = await getStorage(app).bucket().getFiles({ prefix: `users/${uid}/` });
  assert.equal(files.length, 0);
});
