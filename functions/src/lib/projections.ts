/**
 * Deterministic financial maths used by Ask MeFinon and the weekly digest.
 * The LLM never computes these numbers itself (spec §6.3). All amounts are integer minor units.
 */

import { addMonths } from './time.js';

export interface SavingsProjection {
  feasible: boolean;
  monthsNeeded: number | null;
  reachMonth: string | null; // yyyy-MM
  remainingMinor: number;
  schedule: { month: string; balanceMinor: number }[];
  assumptions: string[];
}

export function projectSavings(args: {
  monthlyAmountMinor: number;
  targetMinor: number;
  startBalanceMinor: number;
  startMonth: string; // first month a contribution is made
  annualInterestRate?: number; // e.g. 0.05 for 5%/yr, compounded monthly
}): SavingsProjection {
  const { monthlyAmountMinor, targetMinor, startBalanceMinor, startMonth } = args;
  const rate = (args.annualInterestRate ?? 0) / 12;
  const assumptions = [
    `Saves ${monthlyAmountMinor} every month starting ${startMonth}`,
    `Starts from ${startBalanceMinor}`,
    rate > 0 ? `Earns ${(args.annualInterestRate! * 100).toFixed(2)}%/yr, compounded monthly` : 'No interest earned',
  ];
  const remainingMinor = Math.max(0, targetMinor - startBalanceMinor);
  if (remainingMinor === 0) {
    return { feasible: true, monthsNeeded: 0, reachMonth: addMonths(startMonth, -1), remainingMinor, schedule: [], assumptions };
  }
  if (monthlyAmountMinor <= 0 && rate <= 0) {
    return { feasible: false, monthsNeeded: null, reachMonth: null, remainingMinor, schedule: [], assumptions };
  }
  const schedule: { month: string; balanceMinor: number }[] = [];
  let balance = startBalanceMinor;
  for (let i = 0; i < 600; i++) {
    balance = Math.round(balance * (1 + rate)) + monthlyAmountMinor;
    const month = addMonths(startMonth, i);
    schedule.push({ month, balanceMinor: balance });
    if (balance >= targetMinor) {
      return { feasible: true, monthsNeeded: i + 1, reachMonth: month, remainingMinor, schedule: thin(schedule), assumptions };
    }
  }
  return { feasible: false, monthsNeeded: null, reachMonth: null, remainingMinor, schedule: thin(schedule), assumptions };
}

function thin<T>(rows: T[], max = 24): T[] {
  if (rows.length <= max) return rows;
  const step = Math.ceil(rows.length / max);
  const out = rows.filter((_, i) => i % step === 0);
  if (out[out.length - 1] !== rows[rows.length - 1]) out.push(rows[rows.length - 1]);
  return out;
}

export interface MonthEndForecast {
  month: string;
  spentSoFarMinor: number;
  daysElapsed: number;
  daysInMonth: number;
  forecastMinor: number;
  typicalMonthMinor: number | null;
  vsTypicalPct: number | null;
  assumptions: string[];
}

/**
 * Blends run-rate with history: early in the month the run-rate is noisy, so weight the
 * historical average more; late in the month trust actuals.
 */
export function forecastMonthEnd(args: {
  month: string;
  spentSoFarMinor: number;
  daysElapsed: number;
  daysInMonth: number;
  previousMonthsMinor: number[]; // full-month spending of recent months
}): MonthEndForecast {
  const { month, spentSoFarMinor, daysInMonth } = args;
  const daysElapsed = Math.min(Math.max(args.daysElapsed, 1), daysInMonth);
  const hist = args.previousMonthsMinor.filter((v) => v > 0);
  const typical = hist.length ? Math.round(hist.reduce((a, b) => a + b, 0) / hist.length) : null;
  const runRate = (spentSoFarMinor / daysElapsed) * daysInMonth;
  const progress = daysElapsed / daysInMonth;
  let forecast: number;
  if (typical == null) {
    forecast = runRate;
  } else {
    // remaining days follow a blend of current pace and typical pace
    const remainingDays = daysInMonth - daysElapsed;
    const typicalDaily = typical / daysInMonth;
    const currentDaily = spentSoFarMinor / daysElapsed;
    const blendedDaily = currentDaily * progress + typicalDaily * (1 - progress);
    forecast = spentSoFarMinor + blendedDaily * remainingDays;
  }
  forecast = Math.max(Math.round(forecast), spentSoFarMinor);
  return {
    month,
    spentSoFarMinor,
    daysElapsed,
    daysInMonth,
    forecastMinor: forecast,
    typicalMonthMinor: typical,
    vsTypicalPct: typical ? Math.round(((forecast - typical) / typical) * 100) : null,
    assumptions: [
      `Based on ${daysElapsed}/${daysInMonth} days of ${month}`,
      typical != null ? `Typical month = average of the last ${hist.length} months` : 'No history; uses current pace only',
    ],
  };
}

export interface Affordability {
  canAfford: boolean;
  amountMinor: number;
  byMonth: string;
  liquidNowMinor: number;
  avgMonthlyNetMinor: number;
  monthsUntil: number;
  projectedAvailableMinor: number;
  shortfallMinor: number;
  monthlySavingNeededMinor: number | null;
  assumptions: string[];
}

export function affordability(args: {
  amountMinor: number;
  currentMonth: string;
  byMonth: string;
  liquidNowMinor: number;
  recentMonthlyNetMinor: number[]; // income - expense of recent full months
  bufferMinor?: number; // emergency buffer to keep untouched
}): Affordability {
  const { amountMinor, currentMonth, byMonth, liquidNowMinor } = args;
  const monthsUntil = Math.max(0, monthDiff(currentMonth, byMonth));
  const nets = args.recentMonthlyNetMinor;
  const avgNet = nets.length ? Math.round(nets.reduce((a, b) => a + b, 0) / nets.length) : 0;
  const buffer = args.bufferMinor ?? 0;
  const projected = liquidNowMinor + avgNet * monthsUntil - buffer;
  const shortfall = Math.max(0, amountMinor - projected);
  const needed = shortfall > 0 && monthsUntil > 0
    ? Math.ceil((amountMinor - (liquidNowMinor - buffer)) / monthsUntil)
    : null;
  return {
    canAfford: shortfall === 0,
    amountMinor,
    byMonth,
    liquidNowMinor,
    avgMonthlyNetMinor: avgNet,
    monthsUntil,
    projectedAvailableMinor: projected,
    shortfallMinor: shortfall,
    monthlySavingNeededMinor: needed,
    assumptions: [
      'Liquid = cash + bank + e-wallet + savings balances (credit cards excluded)',
      nets.length ? `Average monthly net (income − spending) over the last ${nets.length} months continues` : 'No history: assumes zero net saving',
      buffer ? `Keeps a buffer of ${buffer} untouched` : 'No emergency buffer reserved',
    ],
  };
}

export function monthDiff(from: string, to: string): number {
  const [fy, fm] = from.split('-').map(Number);
  const [ty, tm] = to.split('-').map(Number);
  return (ty - fy) * 12 + (tm - fm);
}

/** Mean and standard deviation, used for anomaly detection. */
export function stats(values: number[]): { mean: number; sd: number } {
  if (!values.length) return { mean: 0, sd: 0 };
  const mean = values.reduce((a, b) => a + b, 0) / values.length;
  const sd = Math.sqrt(values.reduce((a, b) => a + (b - mean) ** 2, 0) / values.length);
  return { mean, sd };
}

/**
 * Recurring-charge detection: groups by merchant, looks for >=3 charges with
 * near-constant amounts at ~weekly/monthly/yearly intervals.
 */
export interface RecurringCandidate {
  merchantNormalized: string;
  merchant: string;
  cadence: 'weekly' | 'monthly' | 'yearly';
  amountMinor: number;
  lastAt: Date;
  nextExpectedAt: Date;
  occurrences: number;
}

export function detectRecurring(
  txs: { merchantNormalized: string | null; merchant: string | null; amountMinor: number; occurredAt: Date; type: string }[],
): RecurringCandidate[] {
  const groups = new Map<string, typeof txs>();
  for (const t of txs) {
    if (t.type !== 'expense' || !t.merchantNormalized) continue;
    const list = groups.get(t.merchantNormalized) ?? [];
    list.push(t);
    groups.set(t.merchantNormalized, list);
  }
  const day = 86400000;
  const cadences: { name: RecurringCandidate['cadence']; days: number; tol: number }[] = [
    { name: 'weekly', days: 7, tol: 2 },
    { name: 'monthly', days: 30.4, tol: 4 },
    { name: 'yearly', days: 365, tol: 10 },
  ];
  const out: RecurringCandidate[] = [];
  for (const [key, list] of groups) {
    if (list.length < 2) continue;
    const sorted = [...list].sort((a, b) => a.occurredAt.getTime() - b.occurredAt.getTime());
    const gaps = sorted.slice(1).map((t, i) => (t.occurredAt.getTime() - sorted[i].occurredAt.getTime()) / day);
    const amounts = sorted.map((t) => t.amountMinor);
    const { mean, sd } = stats(amounts);
    if (mean <= 0 || sd / mean > 0.1) continue; // amounts must be near-constant
    for (const c of cadences) {
      const minCount = c.name === 'yearly' ? 2 : 3;
      if (sorted.length < minCount) continue;
      if (gaps.every((g) => Math.abs(g - c.days) <= c.tol)) {
        const last = sorted[sorted.length - 1];
        out.push({
          merchantNormalized: key,
          merchant: last.merchant ?? key,
          cadence: c.name,
          amountMinor: Math.round(mean),
          lastAt: last.occurredAt,
          nextExpectedAt: new Date(last.occurredAt.getTime() + c.days * day),
          occurrences: sorted.length,
        });
        break;
      }
    }
  }
  return out;
}
