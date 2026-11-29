import { test } from 'node:test';
import assert from 'node:assert/strict';
import { affordability, detectRecurring, forecastMonthEnd, monthDiff, projectSavings } from '../lib/projections.js';
import { nextDate } from '../lib/recurring.js';

test('projectSavings: 3tr/month to 50tr', () => {
  const p = projectSavings({ monthlyAmountMinor: 3_000_000, targetMinor: 50_000_000, startBalanceMinor: 0, startMonth: '2026-12' });
  assert.ok(p.feasible);
  assert.equal(p.monthsNeeded, 17);
  assert.equal(p.reachMonth, '2028-04');
});

test('projectSavings: already reached / impossible / interest', () => {
  assert.equal(projectSavings({ monthlyAmountMinor: 1, targetMinor: 10, startBalanceMinor: 10, startMonth: '2026-12' }).monthsNeeded, 0);
  assert.equal(projectSavings({ monthlyAmountMinor: 0, targetMinor: 10, startBalanceMinor: 0, startMonth: '2026-12' }).feasible, false);
  const withInterest = projectSavings({ monthlyAmountMinor: 3_000_000, targetMinor: 50_000_000, startBalanceMinor: 0, startMonth: '2026-12', annualInterestRate: 0.06 });
  assert.ok(withInterest.monthsNeeded! <= 17);
});

test('forecastMonthEnd blends pace with history', () => {
  const f = forecastMonthEnd({ month: '2026-11', spentSoFarMinor: 5_000_000, daysElapsed: 10, daysInMonth: 30, previousMonthsMinor: [12_000_000, 12_000_000, 12_000_000] });
  // current daily 500k, typical daily 400k, progress 1/3 -> blended daily * 20 remaining days
  assert.equal(f.forecastMinor, Math.round(5_000_000 + (500_000 / 3 + (400_000 * 2) / 3) * 20));
  assert.equal(f.typicalMonthMinor, 12_000_000);
  const noHist = forecastMonthEnd({ month: '2026-11', spentSoFarMinor: 3_000_000, daysElapsed: 10, daysInMonth: 30, previousMonthsMinor: [] });
  assert.equal(noHist.forecastMinor, 9_000_000);
});

test('affordability', () => {
  const a = affordability({ amountMinor: 15_000_000, currentMonth: '2026-11', byMonth: '2027-03', liquidNowMinor: 5_000_000, recentMonthlyNetMinor: [3_000_000, 2_000_000, 4_000_000] });
  assert.equal(a.monthsUntil, 4);
  assert.equal(a.projectedAvailableMinor, 17_000_000);
  assert.ok(a.canAfford);
  const b = affordability({ amountMinor: 15_000_000, currentMonth: '2026-11', byMonth: '2026-12', liquidNowMinor: 5_000_000, recentMonthlyNetMinor: [3_000_000] });
  assert.ok(!b.canAfford);
  assert.equal(b.shortfallMinor, 7_000_000);
  assert.equal(b.monthlySavingNeededMinor, 10_000_000);
  assert.equal(monthDiff('2026-11', '2027-03'), 4);
});

test('detectRecurring finds monthly subscriptions only', () => {
  const d = (s: string) => new Date(s);
  const txs = [
    ...['2026-08-05', '2026-09-05', '2026-10-05', '2026-11-05'].map((s) => ({ merchantNormalized: 'netflix', merchant: 'Netflix', amountMinor: 260000, occurredAt: d(s), type: 'expense' })),
    ...['2026-10-01', '2026-10-09', '2026-11-20'].map((s, i) => ({ merchantNormalized: 'grab', merchant: 'Grab', amountMinor: 30000 + i * 20000, occurredAt: d(s), type: 'expense' })),
  ];
  const r = detectRecurring(txs);
  assert.equal(r.length, 1);
  assert.equal(r[0].merchant, 'Netflix');
  assert.equal(r[0].cadence, 'monthly');
});

test('nextDate clamps month ends', () => {
  assert.equal(nextDate(new Date('2026-01-31T00:00:00Z'), 'monthly').toISOString().slice(0, 10), '2026-02-28');
  assert.equal(nextDate(new Date('2026-11-29T00:00:00Z'), 'weekly').toISOString().slice(0, 10), '2026-12-06');
  assert.equal(nextDate(new Date('2026-11-29T00:00:00Z'), 'yearly').toISOString().slice(0, 10), '2027-11-29');
});
