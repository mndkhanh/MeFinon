import { test } from 'node:test';
import assert from 'node:assert/strict';
import { quickAddToDraft, receiptToDraft, screenshotToDrafts } from '../lib/normalize.js';
import type { UserContext } from '../lib/userContext.js';
import type { ReceiptModelOutput } from '../schemas.js';

const ctx: UserContext = {
  uid: 'u1', baseCurrency: 'VND', timezone: 'Asia/Ho_Chi_Minh', locale: 'vi-VN',
  categories: [
    { id: 'food', name: 'Food & Drinks', kind: 'expense' },
    { id: 'transport', name: 'Transport', kind: 'expense' },
    { id: 'salary', name: 'Salary', kind: 'income' },
  ],
  accounts: [
    { id: 'cash', name: 'Cash', type: 'cash', currency: 'VND', archived: false },
    { id: 'momo', name: 'MoMo', type: 'ewallet', currency: 'VND', archived: false },
    { id: 'vcb', name: 'Vietcombank', type: 'bank', currency: 'VND', archived: false },
  ],
};
const now = new Date('2026-11-29T05:00:00Z');

const receipt = (over: Partial<ReceiptModelOutput> = {}): ReceiptModelOutput => ({
  isReceipt: true, merchant: 'Highlands Coffee', merchantAddress: null, occurredAt: '2026-11-29T08:15:00',
  currency: 'VND', subtotal: 90000, tax: 9000, tip: null, total: 99000, paymentMethod: 'ewallet',
  lineItems: [{ name: 'Phin sữa đá', qty: 2, unitPrice: 45000, total: 90000 }],
  suggestedCategory: 'Food & Drinks', language: 'vi',
  confidence: { overall: 0.95, total: 0.97, date: 0.9, merchant: 0.95 }, ...over,
});

test('receipt draft: amounts, date, category, account', () => {
  const { draft, warnings } = receiptToDraft(receipt(), ctx, now);
  assert.deepEqual(warnings, []);
  assert.equal(draft.amountMinor, 99000);
  assert.equal(draft.taxMinor, 9000);
  assert.equal(draft.occurredAt, '2026-11-29T01:15:00.000Z');
  assert.equal(draft.categoryId, 'food');
  assert.equal(draft.accountId, 'momo');
  assert.equal(draft.merchantNormalized, 'highlands-coffee');
  assert.deepEqual(draft.lowConfidenceFields, []);
  assert.equal(draft.lineItems[0].totalMinor, 90000);
});

test('receipt draft: mismatched line items flag the amount', () => {
  const { draft, warnings } = receiptToDraft(receipt({ total: 250000 }), ctx, now);
  assert.ok(warnings.some((w) => w.includes('add up')));
  assert.ok(draft.lowConfidenceFields.includes('amount'));
});

test('receipt draft: missing total is computed from items', () => {
  const { draft } = receiptToDraft(receipt({ total: null }), ctx, now);
  assert.equal(draft.amountMinor, 99000);
  assert.ok(draft.lowConfidenceFields.includes('amount'));
});

test('receipt draft: USD keeps cents', () => {
  const { draft } = receiptToDraft(receipt({ currency: 'usd', subtotal: null, tax: null, total: 12.5, lineItems: [] }), ctx, now);
  assert.equal(draft.currency, 'USD');
  assert.equal(draft.amountMinor, 1250);
});

test('receipt draft: missing date and unknown category are low confidence', () => {
  const { draft } = receiptToDraft(receipt({ occurredAt: null, suggestedCategory: 'Nope' }), ctx, now);
  assert.equal(draft.occurredAt, now.toISOString());
  assert.ok(draft.lowConfidenceFields.includes('occurredAt'));
  assert.ok(draft.lowConfidenceFields.includes('categoryId'));
  assert.equal(draft.categorySource, 'none');
});

test('quick add: shorthand amount and account hint', () => {
  const { draft } = quickAddToDraft({
    type: 'expense', amountText: '45k', currency: null, merchant: 'Grab', note: 'to office',
    suggestedCategory: 'Transport', accountHint: 'momo', toAccountHint: null, occurredAt: null, debt: null, confidence: 0.9,
  }, ctx, now);
  assert.equal(draft.amountMinor, 45000);
  assert.equal(draft.accountId, 'momo');
  assert.equal(draft.categoryId, 'transport');
  assert.equal(draft.occurredAt, now.toISOString());
});

test('quick add: transfer resolves both accounts and has no category', () => {
  const { draft } = quickAddToDraft({
    type: 'transfer', amountText: '2tr', currency: null, merchant: null, note: null,
    suggestedCategory: null, accountHint: 'Vietcombank', toAccountHint: 'MoMo', occurredAt: null, debt: null, confidence: 0.9,
  }, ctx, now);
  assert.equal(draft.amountMinor, 2_000_000);
  assert.equal(draft.accountId, 'vcb');
  assert.equal(draft.toAccountId, 'momo');
  assert.equal(draft.categoryId, null);
  assert.deepEqual(draft.lowConfidenceFields, []);
});

test('quick add: unreadable amount yields warning', () => {
  const { draft, warnings } = quickAddToDraft({
    type: 'expense', amountText: 'some', currency: null, merchant: null, note: null,
    suggestedCategory: null, accountHint: null, toAccountHint: null, occurredAt: null, debt: null, confidence: 0.5,
  }, ctx, now);
  assert.equal(draft.amountMinor, 0);
  assert.equal(draft.accountId, 'cash');
  assert.equal(warnings.length, 1);
});

test('screenshot drafts map source app to account', () => {
  const drafts = screenshotToDrafts({
    source: 'MoMo',
    transactions: [
      { type: 'expense', amount: 1250000, currency: 'VND', counterparty: 'Điện lực', description: 'Tiền điện T11', occurredAt: '2026-11-28T20:00:00', suggestedCategory: null, confidence: 0.9 },
      { type: 'income', amount: 500000, currency: 'VND', counterparty: 'Nguyen Van A', description: null, occurredAt: null, suggestedCategory: 'Salary', confidence: 0.5 },
      { type: 'expense', amount: 0, currency: 'VND', counterparty: null, description: null, occurredAt: null, suggestedCategory: null, confidence: 0.9 },
    ],
  }, ctx, now);
  assert.equal(drafts.length, 2);
  assert.equal(drafts[0].accountId, 'momo');
  assert.equal(drafts[0].merchantNormalized, 'dien-luc');
  assert.equal(drafts[1].categoryId, 'salary');
  assert.ok(drafts[1].lowConfidenceFields.includes('amount'));
});

// ---------- Debts with people ----------

const withNam: UserContext = {
  ...ctx,
  accounts: [...ctx.accounts, { id: 'nam', name: 'Nam', type: 'person', currency: 'VND', archived: false }, { id: 'an', name: 'An', type: 'person', currency: 'VND', archived: false }],
};
const debtNote = (action: 'lend' | 'borrow' | 'repaid_to_me' | 'repay', person: string, accountHint: string | null = null) => ({
  type: 'transfer' as const, amountText: '500k', currency: null, merchant: null, note: null, suggestedCategory: null,
  accountHint, toAccountHint: null, occurredAt: null, debt: { action, person }, confidence: 0.9,
});

test('debt: lending moves money from your account to the person', () => {
  const { draft } = quickAddToDraft(debtNote('lend', 'nam'), withNam, now);
  assert.equal(draft.type, 'transfer');
  assert.equal(draft.accountId, 'cash');
  assert.equal(draft.toAccountId, 'nam');
  assert.equal(draft.categoryId, null);
  assert.equal(draft.newPerson, null);
});

test('debt: being repaid moves money from the person into the named account', () => {
  const { draft } = quickAddToDraft(debtNote('repaid_to_me', 'Nam', 'momo'), withNam, now);
  assert.equal(draft.accountId, 'nam');
  assert.equal(draft.toAccountId, 'momo');
});

test('debt: borrowing and repaying have the right direction', () => {
  assert.equal(quickAddToDraft(debtNote('borrow', 'Nam'), withNam, now).draft.accountId, 'nam');
  assert.equal(quickAddToDraft(debtNote('repay', 'Nam'), withNam, now).draft.toAccountId, 'nam');
});

test('debt: unknown person is created on save, on the right side', () => {
  const lend = quickAddToDraft(debtNote('lend', 'Đức'), withNam, now).draft;
  assert.equal(lend.toAccountId, null);
  assert.deepEqual(lend.newPerson, { name: 'Đức', side: 'to' });
  const borrow = quickAddToDraft(debtNote('borrow', 'Mai'), withNam, now).draft;
  assert.equal(borrow.accountId, null);
  assert.deepEqual(borrow.newPerson, { name: 'Mai', side: 'from' });
});

test('debt: person names match exactly (accent-insensitive), never fuzzily', () => {
  const ctx2: UserContext = { ...withNam, accounts: [...withNam.accounts, { id: 'duc', name: 'Đức', type: 'person', currency: 'VND', archived: false }] };
  assert.equal(quickAddToDraft(debtNote('lend', 'duc'), ctx2, now).draft.toAccountId, 'duc');
  // "An" must not swallow "Vietcombank" (which contains "an") or the default cash account.
  const { draft } = quickAddToDraft({ ...debtNote('lend', 'Nam'), debt: null, type: 'expense', accountHint: 'vietcombank', suggestedCategory: 'Transport' }, withNam, now);
  assert.equal(draft.accountId, 'vcb');
});

test('debt: default account is never a person', () => {
  const peopleFirst: UserContext = { ...ctx, accounts: [{ id: 'nam', name: 'Nam', type: 'person', currency: 'VND', archived: false }, ...ctx.accounts.slice(1)] };
  const { draft } = quickAddToDraft({ ...debtNote('lend', 'x'), debt: null, type: 'expense' }, peopleFirst, now);
  assert.equal(draft.accountId, 'momo');
});
