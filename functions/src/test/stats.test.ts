import { test } from 'node:test';
import assert from 'node:assert/strict';
import { contribution, crossedThresholds, mergeContributions, type TxLike } from '../lib/stats.js';

const TZ = 'Asia/Ho_Chi_Minh';
const CURRENCIES: Record<string, string> = { cash: 'VND', vcb: 'VND', usd: 'USD' };
const cur = (id: string) => CURRENCIES[id];
const tx = (o: Partial<TxLike>): TxLike => ({
  type: 'expense', amountMinor: 50000, amountBaseMinor: 50000, currency: 'VND', accountId: 'cash',
  categoryId: 'food', occurredAt: new Date('2026-11-10T03:00:00Z'), ...o,
});

test('expense contributes to month and debits account', () => {
  const c = contribution(tx({}), TZ, cur);
  assert.equal(c.month, '2026-11');
  assert.equal(c.expenseMinor, 50000);
  assert.deepEqual(c.byCategory, { food: 50000 });
  assert.deepEqual(c.accountDeltas, { cash: -50000 });
});

test('edit = remove before + add after; category move nets out', () => {
  const before = contribution(tx({}), TZ, cur, -1);
  const after = contribution(tx({ categoryId: 'transport', amountMinor: 70000, amountBaseMinor: 70000 }), TZ, cur, 1);
  const { months, accounts } = mergeContributions([before, after]);
  const m = months.get('2026-11')!;
  assert.equal(m.expenseMinor, 20000);
  assert.equal(m.txCount, 0);
  assert.deepEqual(m.byCategory, { food: -50000, transport: 70000 });
  assert.deepEqual(accounts, { cash: -20000 });
});

test('transfer moves money without income/expense', () => {
  const c = contribution(tx({ type: 'transfer', accountId: 'vcb', toAccountId: 'cash', categoryId: null }), TZ, cur);
  assert.equal(c.expenseMinor, 0);
  assert.equal(c.incomeMinor, 0);
  assert.deepEqual(c.accountDeltas, { vcb: -50000, cash: 50000 });
});

test('foreign-currency expense uses base amount on base-currency account', () => {
  const c = contribution(tx({ currency: 'USD', amountMinor: 1000, amountBaseMinor: 255000 }), TZ, cur);
  assert.deepEqual(c.accountDeltas, { cash: -255000 });
  const u = contribution(tx({ currency: 'USD', amountMinor: 1000, amountBaseMinor: 255000, accountId: 'usd' }), TZ, cur);
  assert.deepEqual(u.accountDeltas, { usd: -1000 });
});

test('moving a transaction across months updates both', () => {
  const before = contribution(tx({}), TZ, cur, -1);
  const after = contribution(tx({ occurredAt: new Date('2026-12-02T03:00:00Z') }), TZ, cur, 1);
  const { months, accounts } = mergeContributions([before, after]);
  assert.equal(months.get('2026-11')!.expenseMinor, -50000);
  assert.equal(months.get('2026-12')!.expenseMinor, 50000);
  assert.deepEqual(accounts, { cash: 0 });
});

test('crossedThresholds only fires on upward crossings', () => {
  assert.deepEqual(crossedThresholds(70, 85, 100, [0.8, 1]), [0.8]);
  assert.deepEqual(crossedThresholds(70, 120, 100, [0.8, 1]), [0.8, 1]);
  assert.deepEqual(crossedThresholds(85, 90, 100, [0.8, 1]), []);
  assert.deepEqual(crossedThresholds(90, 70, 100, [0.8, 1]), []);
  assert.deepEqual(crossedThresholds(0, 50, 0, [0.8, 1]), []);
});
