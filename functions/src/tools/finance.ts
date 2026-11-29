import { Timestamp } from 'firebase-admin/firestore';
import { userRef } from '../lib/admin.js';
import { addMonths, monthKey, monthRange, tzOffsetMinutes } from '../lib/time.js';
import { affordability, detectRecurring, forecastMonthEnd, projectSavings } from '../lib/projections.js';
import type { UserContext } from '../lib/userContext.js';

/**
 * Data access used by Ask MeFinon tools and the weekly digest. Every query is scoped to ctx.uid.
 * Amounts returned are integer minor units in the user's base currency unless stated.
 */

const LIQUID = new Set(['cash', 'bank', 'ewallet', 'savings']);

export function currentMonth(ctx: UserContext, now = new Date()): string {
  return monthKey(now, ctx.timezone);
}

export async function monthlyStats(ctx: UserContext, fromMonth: string, toMonth: string) {
  const snap = await userRef(ctx.uid)
    .collection('monthlyStats')
    .where('month', '>=', fromMonth)
    .where('month', '<=', toMonth)
    .get();
  const byMonth = new Map(snap.docs.map((d) => [d.id, d.data()]));
  const rows: { month: string; incomeMinor: number; expenseMinor: number; netMinor: number; txCount: number; byCategory: Record<string, number> }[] = [];
  for (let m = fromMonth; m <= toMonth; m = addMonths(m, 1)) {
    const d = byMonth.get(m);
    const income = (d?.incomeMinor as number) ?? 0;
    const expense = (d?.expenseMinor as number) ?? 0;
    rows.push({ month: m, incomeMinor: income, expenseMinor: expense, netMinor: income - expense, txCount: (d?.txCount as number) ?? 0, byCategory: (d?.byCategory as Record<string, number>) ?? {} });
  }
  return rows;
}

export function categoryName(ctx: UserContext, id: string): string {
  if (id === '_none') return 'Uncategorized';
  return ctx.categories.find((c) => c.id === id)?.name ?? 'Unknown category';
}

export async function spendingByCategory(ctx: UserContext, fromMonth: string, toMonth: string) {
  const rows = await monthlyStats(ctx, fromMonth, toMonth);
  const totals: Record<string, number> = {};
  for (const r of rows) for (const [k, v] of Object.entries(r.byCategory)) totals[k] = (totals[k] ?? 0) + v;
  const total = Object.values(totals).reduce((a, b) => a + b, 0);
  return {
    fromMonth,
    toMonth,
    currency: ctx.baseCurrency,
    totalMinor: total,
    categories: Object.entries(totals)
      .filter(([, v]) => v !== 0)
      .sort((a, b) => b[1] - a[1])
      .map(([id, v]) => ({ categoryId: id, name: categoryName(ctx, id), amountMinor: v, sharePct: total ? Math.round((v / total) * 1000) / 10 : 0 })),
  };
}

export interface TxFilter {
  fromDate?: string; // yyyy-MM-dd local
  toDate?: string; // inclusive
  type?: 'expense' | 'income' | 'transfer';
  categoryName?: string;
  merchantContains?: string;
  minAmountMinor?: number;
  maxAmountMinor?: number;
  limit?: number;
}

export async function findTransactions(ctx: UserContext, f: TxFilter) {
  const tzMs = (d: Date) => tzOffsetMinutes(d, ctx.timezone) * 60000;
  const toInstant = (s: string, endOfDay: boolean) => {
    const base = new Date(`${s}T${endOfDay ? '23:59:59' : '00:00:00'}Z`);
    return new Date(base.getTime() - tzMs(base));
  };
  let q: FirebaseFirestore.Query = userRef(ctx.uid).collection('transactions');
  if (f.fromDate) q = q.where('occurredAt', '>=', Timestamp.fromDate(toInstant(f.fromDate, false)));
  if (f.toDate) q = q.where('occurredAt', '<=', Timestamp.fromDate(toInstant(f.toDate, true)));
  q = q.orderBy('occurredAt', 'desc').limit(1000);
  const snap = await q.get();
  const catId = f.categoryName
    ? ctx.categories.find((c) => c.name.toLowerCase() === f.categoryName!.toLowerCase())?.id ?? '__no_match__'
    : null;
  const needle = f.merchantContains?.toLowerCase();
  const rows = snap.docs
    .map((d) => ({ id: d.id, ...d.data() }) as Record<string, any>)
    .filter((t) => !f.type || t.type === f.type)
    .filter((t) => !catId || t.categoryId === catId)
    .filter((t) => !needle || `${t.merchant ?? ''} ${t.note ?? ''}`.toLowerCase().includes(needle))
    .filter((t) => f.minAmountMinor == null || t.amountBaseMinor >= f.minAmountMinor)
    .filter((t) => f.maxAmountMinor == null || t.amountBaseMinor <= f.maxAmountMinor);
  const sum = rows.reduce((s, t) => s + (t.type === 'income' ? t.amountBaseMinor : t.type === 'expense' ? t.amountBaseMinor : 0), 0);
  const limit = Math.min(f.limit ?? 20, 50);
  return {
    matchCount: rows.length,
    totalMinor: sum,
    currency: ctx.baseCurrency,
    transactions: rows.slice(0, limit).map((t) => ({
      id: t.id,
      type: t.type,
      amountMinor: t.amountMinor,
      currency: t.currency,
      merchant: t.merchant ?? null,
      category: t.categoryId ? categoryName(ctx, t.categoryId) : null,
      date: (t.occurredAt as Timestamp).toDate().toISOString(),
      note: t.note ?? null,
    })),
  };
}

export async function accountBalances(ctx: UserContext) {
  const snap = await userRef(ctx.uid).collection('accounts').where('archived', '==', false).get();
  const accounts = snap.docs.map((d) => ({
    id: d.id,
    name: d.data().name as string,
    type: d.data().type as string,
    currency: d.data().currency as string,
    balanceMinor: (d.data().balanceMinor as number) ?? (d.data().openingBalanceMinor as number) ?? 0,
  }));
  const inBase = accounts.filter((a) => a.currency === ctx.baseCurrency);
  const netWorthMinor = inBase.reduce((s, a) => s + a.balanceMinor, 0);
  const liquidMinor = inBase.filter((a) => LIQUID.has(a.type)).reduce((s, a) => s + a.balanceMinor, 0);
  return {
    currency: ctx.baseCurrency,
    netWorthMinor,
    liquidMinor,
    accounts,
    note: accounts.length !== inBase.length ? 'Accounts in other currencies are listed but not included in totals.' : null,
  };
}

/** Debts with people (person accounts). balance > 0: they owe the user; < 0: the user owes them. */
export async function debts(ctx: UserContext, now = new Date()) {
  const snap = await userRef(ctx.uid).collection('accounts').where('type', '==', 'person').get();
  const people = snap.docs
    .filter((d) => !d.data().archived)
    .map((d) => {
      const a = d.data();
      const balanceMinor = (a.balanceMinor as number) ?? (a.openingBalanceMinor as number) ?? 0;
      const due = (a.dueAt as Timestamp | null | undefined)?.toDate() ?? null;
      return {
        name: a.name as string,
        currency: a.currency as string,
        balanceMinor,
        direction: balanceMinor > 0 ? 'owes_user' : balanceMinor < 0 ? 'user_owes' : 'settled',
        amountMinor: Math.abs(balanceMinor),
        dueDate: due ? due.toISOString().slice(0, 10) : null,
        overdue: !!due && balanceMinor !== 0 && due.getTime() < now.getTime(),
      };
    })
    .sort((a, b) => b.amountMinor - a.amountMinor);
  const inBase = people.filter((p) => p.currency === ctx.baseCurrency);
  return {
    currency: ctx.baseCurrency,
    owedToUserMinor: inBase.filter((p) => p.balanceMinor > 0).reduce((s, p) => s + p.balanceMinor, 0),
    userOwesMinor: inBase.filter((p) => p.balanceMinor < 0).reduce((s, p) => s - p.balanceMinor, 0),
    people,
  };
}

export async function budgetStatus(ctx: UserContext, month: string) {
  const [budgets, stats] = await Promise.all([
    userRef(ctx.uid).collection('budgets').get(),
    userRef(ctx.uid).collection('monthlyStats').doc(month).get(),
  ]);
  const byCat = (stats.data()?.byCategory as Record<string, number>) ?? {};
  return {
    month,
    currency: ctx.baseCurrency,
    budgets: budgets.docs.map((b) => {
      const d = b.data();
      const spent = byCat[d.categoryId] ?? 0;
      return {
        category: categoryName(ctx, d.categoryId),
        categoryId: d.categoryId as string,
        budgetMinor: d.amountMinor as number,
        spentMinor: spent,
        remainingMinor: (d.amountMinor as number) - spent,
        usedPct: d.amountMinor ? Math.round((spent / d.amountMinor) * 100) : 0,
      };
    }),
  };
}

function daysInfo(ctx: UserContext, month: string, now = new Date()) {
  const { start, end } = monthRange(month, ctx.timezone);
  const daysInMonth = Math.round((end.getTime() - start.getTime()) / 86400000);
  const elapsed = Math.min(daysInMonth, Math.max(1, Math.ceil((now.getTime() - start.getTime()) / 86400000)));
  return { daysInMonth, elapsed };
}

export async function monthEndForecast(ctx: UserContext, month?: string, now = new Date()) {
  const m = month ?? currentMonth(ctx, now);
  const rows = await monthlyStats(ctx, addMonths(m, -3), m);
  const current = rows[rows.length - 1];
  const { daysInMonth, elapsed } = daysInfo(ctx, m, now);
  const isCurrent = m === currentMonth(ctx, now);
  return {
    currency: ctx.baseCurrency,
    ...forecastMonthEnd({
      month: m,
      spentSoFarMinor: current.expenseMinor,
      daysElapsed: isCurrent ? elapsed : daysInMonth,
      daysInMonth,
      previousMonthsMinor: rows.slice(0, -1).map((r) => r.expenseMinor),
    }),
  };
}

/** Average net (income − expense) of the last `n` full months. */
async function recentNets(ctx: UserContext, n: number, now = new Date()) {
  const cm = currentMonth(ctx, now);
  const rows = await monthlyStats(ctx, addMonths(cm, -n), addMonths(cm, -1));
  return rows.filter((r) => r.txCount > 0).map((r) => r.netMinor);
}

export async function savingsProjection(
  ctx: UserContext,
  args: { monthlyAmountMinor?: number; targetMinor: number; startBalanceMinor?: number; annualInterestRate?: number },
  now = new Date(),
) {
  let monthly = args.monthlyAmountMinor;
  const assumptionsExtra: string[] = [];
  if (monthly == null) {
    const nets = await recentNets(ctx, 3, now);
    monthly = nets.length ? Math.round(nets.reduce((a, b) => a + b, 0) / nets.length) : 0;
    assumptionsExtra.push(`Monthly saving = your average net of the last ${nets.length} months`);
  }
  const start = args.startBalanceMinor ?? 0;
  const p = projectSavings({
    monthlyAmountMinor: monthly,
    targetMinor: args.targetMinor,
    startBalanceMinor: start,
    startMonth: addMonths(currentMonth(ctx, now), 1),
    annualInterestRate: args.annualInterestRate,
  });
  return { currency: ctx.baseCurrency, monthlyAmountMinor: monthly, ...p, assumptions: [...assumptionsExtra, ...p.assumptions] };
}

export async function affordabilityCheck(ctx: UserContext, args: { amountMinor: number; byMonth?: string; bufferMinor?: number }, now = new Date()) {
  const cm = currentMonth(ctx, now);
  const [bal, nets] = await Promise.all([accountBalances(ctx), recentNets(ctx, 3, now)]);
  return {
    currency: ctx.baseCurrency,
    ...affordability({
      amountMinor: args.amountMinor,
      currentMonth: cm,
      byMonth: args.byMonth ?? cm,
      liquidNowMinor: bal.liquidMinor,
      recentMonthlyNetMinor: nets,
      bufferMinor: args.bufferMinor,
    }),
  };
}

export async function recurringCharges(ctx: UserContext, now = new Date()) {
  const since = new Date(now.getTime() - 400 * 86400000);
  const snap = await userRef(ctx.uid).collection('transactions').where('occurredAt', '>=', Timestamp.fromDate(since)).get();
  const txs = snap.docs.map((d) => {
    const t = d.data();
    return {
      merchantNormalized: (t.merchantNormalized as string) ?? null,
      merchant: (t.merchant as string) ?? null,
      amountMinor: t.amountBaseMinor as number,
      occurredAt: (t.occurredAt as Timestamp).toDate(),
      type: t.type as string,
    };
  });
  return detectRecurring(txs);
}
