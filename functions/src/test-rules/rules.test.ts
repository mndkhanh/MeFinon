/**
 * Security rules tests (spec §7). Run with the emulators:
 *   firebase emulators:exec --only firestore,storage --project demo-mefinon "npm --prefix functions run test:rules"
 */
import { after, before, beforeEach, test } from 'node:test';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, setDoc, Timestamp, updateDoc } from 'firebase/firestore';
import { ref, uploadBytes } from 'firebase/storage';

let env: RulesTestEnvironment;
const root = resolve(__dirname, '../../..');

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-mefinon',
    firestore: { rules: readFileSync(resolve(root, 'firestore.rules'), 'utf8'), host: '127.0.0.1', port: 8080 },
    storage: { rules: readFileSync(resolve(root, 'storage.rules'), 'utf8'), host: '127.0.0.1', port: 9199 },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
});

after(async () => {
  await env.cleanup();
});

const alice = () => env.authenticatedContext('alice').firestore();
const bob = () => env.authenticatedContext('bob').firestore();
const anon = () => env.unauthenticatedContext().firestore();

const tx = (over: Record<string, unknown> = {}) => ({
  type: 'expense',
  amountMinor: 45000,
  currency: 'VND',
  amountBaseMinor: 45000,
  accountId: 'cash',
  occurredAt: Timestamp.now(),
  source: 'manual',
  merchant: 'Highlands',
  note: null,
  ...over,
});

const account = (over: Record<string, unknown> = {}) => ({
  name: 'Cash',
  type: 'cash',
  currency: 'VND',
  openingBalanceMinor: 0,
  archived: false,
  ...over,
});

test('owner can write and read their profile; others cannot', async () => {
  await assertSucceeds(setDoc(doc(alice(), 'users/alice'), { baseCurrency: 'VND', locale: 'vi-VN', timezone: 'Asia/Ho_Chi_Minh', onboarded: true }));
  await assertSucceeds(getDoc(doc(alice(), 'users/alice')));
  await assertFails(getDoc(doc(bob(), 'users/alice')));
  await assertFails(getDoc(doc(anon(), 'users/alice')));
  await assertFails(setDoc(doc(alice(), 'users/alice'), { baseCurrency: 'VND', isAdmin: true }));
});

test('transactions are validated and private', async () => {
  await assertSucceeds(setDoc(doc(alice(), 'users/alice/transactions/t1'), tx()));
  await assertFails(getDoc(doc(bob(), 'users/alice/transactions/t1')));
  await assertFails(setDoc(doc(bob(), 'users/alice/transactions/t2'), tx()));
  // Money must be a positive integer of minor units.
  await assertFails(setDoc(doc(alice(), 'users/alice/transactions/t3'), tx({ amountMinor: 12.5 })));
  await assertFails(setDoc(doc(alice(), 'users/alice/transactions/t3'), tx({ amountMinor: -5 })));
  await assertFails(setDoc(doc(alice(), 'users/alice/transactions/t3'), tx({ type: 'gift' })));
  await assertFails(setDoc(doc(alice(), 'users/alice/transactions/t3'), tx({ currency: 'DONG' })));
  await assertFails(setDoc(doc(alice(), 'users/alice/transactions/t3'), tx({ occurredAt: '2026-01-01' })));
  // Transfers need a different destination account.
  await assertFails(setDoc(doc(alice(), 'users/alice/transactions/t4'), tx({ type: 'transfer' })));
  await assertFails(setDoc(doc(alice(), 'users/alice/transactions/t4'), tx({ type: 'transfer', toAccountId: 'cash' })));
  await assertSucceeds(setDoc(doc(alice(), 'users/alice/transactions/t4'), tx({ type: 'transfer', toAccountId: 'bank' })));
  await assertSucceeds(deleteDoc(doc(alice(), 'users/alice/transactions/t1')));
});

test('clients cannot set cached balances', async () => {
  await assertFails(setDoc(doc(alice(), 'users/alice/accounts/a1'), account({ balanceMinor: 999999999 })));
  await assertSucceeds(setDoc(doc(alice(), 'users/alice/accounts/a1'), account()));
  await env.withSecurityRulesDisabled(async (ctx) => {
    await updateDoc(doc(ctx.firestore(), 'users/alice/accounts/a1'), { balanceMinor: 100 });
  });
  await assertSucceeds(updateDoc(doc(alice(), 'users/alice/accounts/a1'), { name: 'Wallet' }));
  await assertFails(updateDoc(doc(alice(), 'users/alice/accounts/a1'), { balanceMinor: 5 }));
});

test('debts: person accounts with an optional due date', async () => {
  const p = 'users/alice/accounts/nam';
  await assertSucceeds(setDoc(doc(alice(), p), account({ name: 'Nam', type: 'person', openingBalanceMinor: -200000, dueAt: new Date() })));
  await assertSucceeds(updateDoc(doc(alice(), p), { dueAt: null }));
  await assertFails(updateDoc(doc(alice(), p), { dueAt: 'tomorrow' }));
  await assertFails(updateDoc(doc(alice(), p), { remindedFor: '2026-12-01' }));
  await assertFails(setDoc(doc(alice(), 'users/alice/accounts/x'), account({ type: 'friend' })));
  await assertSucceeds(setDoc(doc(alice(), 'users/alice/transactions/lend'), tx({ type: 'transfer', accountId: 'cash', toAccountId: 'nam' })));
});

test('server-maintained data is read-only for clients', async () => {
  await assertFails(setDoc(doc(alice(), 'users/alice/monthlyStats/2026-11'), { expenseMinor: 0 }));
  await assertSucceeds(getDoc(doc(alice(), 'users/alice/monthlyStats/2026-11')));
  await assertFails(setDoc(doc(alice(), 'users/alice/insights/i1'), { title: 'fake' }));
  await assertFails(setDoc(doc(alice(), 'users/alice/chats/c1'), { title: 'x' }));
  await assertFails(setDoc(doc(alice(), 'users/alice/_events/e1'), { at: 1 }));

  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/alice/insights/i1'), { title: 'Digest', body: '...', kind: 'digest' });
  });
  await assertSucceeds(updateDoc(doc(alice(), 'users/alice/insights/i1'), { rating: 1 }));
  await assertFails(updateDoc(doc(alice(), 'users/alice/insights/i1'), { title: 'changed' }));
});

test('receipts: client creates and confirms, only functions write extraction', async () => {
  const r = { storagePath: 'users/alice/receipts/r1.jpg', status: 'uploaded', kind: 'receipt', extraPaths: [] };
  await assertFails(setDoc(doc(alice(), 'users/alice/receipts/r1'), { ...r, status: 'extracted' }));
  await assertFails(setDoc(doc(alice(), 'users/alice/receipts/r1'), { ...r, extraction: { drafts: [] } }));
  await assertSucceeds(setDoc(doc(alice(), 'users/alice/receipts/r1'), r));
  await assertFails(updateDoc(doc(alice(), 'users/alice/receipts/r1'), { extraction: { drafts: [] } }));
  await assertFails(updateDoc(doc(alice(), 'users/alice/receipts/r1'), { status: 'extracted' }));
  await assertSucceeds(updateDoc(doc(alice(), 'users/alice/receipts/r1'), { status: 'confirmed', transactionIds: ['t1'] }));
  await assertFails(getDoc(doc(bob(), 'users/alice/receipts/r1')));
});

test('budgets require a positive monthly amount', async () => {
  await assertSucceeds(setDoc(doc(alice(), 'users/alice/budgets/food'), { categoryId: 'food', amountMinor: 3000000, period: 'monthly' }));
  await assertFails(setDoc(doc(alice(), 'users/alice/budgets/food'), { categoryId: 'food', amountMinor: 0, period: 'monthly' }));
  await assertFails(setDoc(doc(alice(), 'users/alice/budgets/food'), { categoryId: 'food', amountMinor: 1, period: 'daily' }));
});

test('storage: owner-only images under 10 MB', async () => {
  const img = new Uint8Array([0xff, 0xd8, 0xff]);
  const aliceStorage = env.authenticatedContext('alice').storage();
  const bobStorage = env.authenticatedContext('bob').storage();
  await assertSucceeds(uploadBytes(ref(aliceStorage, 'users/alice/receipts/r1.jpg'), img, { contentType: 'image/jpeg' }));
  await assertFails(uploadBytes(ref(bobStorage, 'users/alice/receipts/r2.jpg'), img, { contentType: 'image/jpeg' }));
  await assertFails(uploadBytes(ref(aliceStorage, 'users/alice/receipts/r3.pdf'), img, { contentType: 'application/pdf' }));
  await assertFails(uploadBytes(ref(aliceStorage, 'public/x.jpg'), img, { contentType: 'image/jpeg' }));
});
