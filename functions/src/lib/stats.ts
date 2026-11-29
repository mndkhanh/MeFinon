import { monthKey } from './time.js';

/** Minimal transaction shape needed for aggregates. */
export interface TxLike {
  type: 'expense' | 'income' | 'transfer';
  amountMinor: number;
  amountBaseMinor: number;
  currency: string;
  accountId: string;
  toAccountId?: string | null;
  toAmountMinor?: number | null; // for cross-currency transfers
  categoryId?: string | null;
  occurredAt: Date;
}

export interface Contribution {
  month: string;
  incomeMinor: number;
  expenseMinor: number;
  txCount: number;
  byCategory: Record<string, number>; // expense by category (base currency)
  incomeByCategory: Record<string, number>;
  accountDeltas: Record<string, number>; // in each account's own currency
}

const UNCATEGORIZED = '_none';

/**
 * What a single transaction contributes to monthly stats and account balances.
 * `accountCurrency` resolves an account's currency so cross-currency amounts land correctly.
 */
export function contribution(
  tx: TxLike,
  timeZone: string,
  accountCurrency: (accountId: string) => string | undefined,
  sign: 1 | -1 = 1,
): Contribution {
  const c: Contribution = {
    month: monthKey(tx.occurredAt, timeZone),
    incomeMinor: 0,
    expenseMinor: 0,
    txCount: sign,
    byCategory: {},
    incomeByCategory: {},
    accountDeltas: {},
  };
  const amountFor = (accountId: string) => {
    const cur = accountCurrency(accountId);
    if (!cur || cur === tx.currency) return tx.amountMinor;
    return tx.amountBaseMinor; // account in base currency, tx in foreign currency
  };
  const add = (rec: Record<string, number>, key: string, v: number) => {
    rec[key] = (rec[key] ?? 0) + v;
  };
  const cat = tx.categoryId || UNCATEGORIZED;

  if (tx.type === 'expense') {
    c.expenseMinor = sign * tx.amountBaseMinor;
    add(c.byCategory, cat, sign * tx.amountBaseMinor);
    add(c.accountDeltas, tx.accountId, -sign * amountFor(tx.accountId));
  } else if (tx.type === 'income') {
    c.incomeMinor = sign * tx.amountBaseMinor;
    add(c.incomeByCategory, cat, sign * tx.amountBaseMinor);
    add(c.accountDeltas, tx.accountId, sign * amountFor(tx.accountId));
  } else if (tx.toAccountId) {
    add(c.accountDeltas, tx.accountId, -sign * amountFor(tx.accountId));
    const toAmount = tx.toAmountMinor ?? amountFor(tx.toAccountId);
    add(c.accountDeltas, tx.toAccountId, sign * toAmount);
  }
  return c;
}

/** Merges contributions (e.g. "remove before" + "add after") into per-month and per-account deltas. */
export function mergeContributions(list: Contribution[]): {
  months: Map<string, Omit<Contribution, 'month' | 'accountDeltas'>>;
  accounts: Record<string, number>;
} {
  const months = new Map<string, Omit<Contribution, 'month' | 'accountDeltas'>>();
  const accounts: Record<string, number> = {};
  for (const c of list) {
    const m = months.get(c.month) ?? { incomeMinor: 0, expenseMinor: 0, txCount: 0, byCategory: {}, incomeByCategory: {} };
    m.incomeMinor += c.incomeMinor;
    m.expenseMinor += c.expenseMinor;
    m.txCount += c.txCount;
    for (const [k, v] of Object.entries(c.byCategory)) m.byCategory[k] = (m.byCategory[k] ?? 0) + v;
    for (const [k, v] of Object.entries(c.incomeByCategory)) m.incomeByCategory[k] = (m.incomeByCategory[k] ?? 0) + v;
    months.set(c.month, m);
    for (const [k, v] of Object.entries(c.accountDeltas)) accounts[k] = (accounts[k] ?? 0) + v;
  }
  return { months, accounts };
}

/** Thresholds (e.g. 0.8, 1.0) crossed upward when spending moves from `before` to `after`. */
export function crossedThresholds(beforeMinor: number, afterMinor: number, budgetMinor: number, thresholds: number[]): number[] {
  if (budgetMinor <= 0 || afterMinor <= beforeMinor) return [];
  return thresholds.filter((t) => beforeMinor < t * budgetMinor && afterMinor >= t * budgetMinor);
}

export function txFromDoc(d: FirebaseFirestore.DocumentData): TxLike {
  const occurred = d.occurredAt?.toDate ? d.occurredAt.toDate() : new Date(d.occurredAt);
  return {
    type: d.type,
    amountMinor: d.amountMinor,
    amountBaseMinor: d.amountBaseMinor ?? d.amountMinor,
    currency: d.currency,
    accountId: d.accountId,
    toAccountId: d.toAccountId ?? null,
    toAmountMinor: d.toAmountMinor ?? null,
    categoryId: d.categoryId ?? null,
    occurredAt: occurred,
  };
}
