import { fromMinor, currencyDecimals } from './money.js';
import { tzOffsetMinutes } from './time.js';

/** "yyyy-MM-dd" of an instant in `timeZone`. */
export function localDateKey(at: Date, timeZone: string): string {
  return new Date(at.getTime() + tzOffsetMinutes(at, timeZone) * 60000).toISOString().slice(0, 10);
}

export function formatMoney(minor: number, currency: string): string {
  const major = fromMinor(Math.abs(minor), currency);
  const d = currencyDecimals(currency);
  if (currency === 'VND') return `${new Intl.NumberFormat('vi-VN').format(major)} ₫`;
  return `${new Intl.NumberFormat('en-US', { minimumFractionDigits: d, maximumFractionDigits: d }).format(major)} ${currency}`;
}

export interface DebtForReminder {
  name: string;
  currency: string;
  balanceMinor: number;
  dueAt: Date | null;
  archived: boolean;
  remindedFor?: string | null;
}

/**
 * Decides whether a debt needs a push today (daily job): once per due date, when it is due
 * tomorrow, today or already overdue, and only while something is still owed.
 * Returns the reminder text and the key to store in `remindedFor`, or null.
 */
export function debtReminder(
  d: DebtForReminder,
  now: Date,
  timeZone: string,
  lang: 'vi' | 'en',
): { key: string; title: string; body: string } | null {
  if (!d.dueAt || d.archived || d.balanceMinor === 0) return null;
  const due = localDateKey(d.dueAt, timeZone);
  if (d.remindedFor === due) return null;
  const today = localDateKey(now, timeZone);
  const tomorrow = localDateKey(new Date(now.getTime() + 86400000), timeZone);
  if (due > tomorrow) return null;

  const amount = formatMoney(d.balanceMinor, d.currency);
  const theyOwe = d.balanceMinor > 0;
  const when = due === tomorrow ? 'tomorrow' : due === today ? 'today' : 'overdue';
  const vi = lang === 'vi';
  const title = vi
    ? (theyOwe ? `${d.name} nợ bạn ${amount}` : `Bạn nợ ${d.name} ${amount}`)
    : (theyOwe ? `${d.name} owes you ${amount}` : `You owe ${d.name} ${amount}`);
  const body = vi
    ? { tomorrow: 'Đến hạn ngày mai.', today: 'Đến hạn hôm nay.', overdue: `Đã quá hạn (${due}).` }[when]
    : { tomorrow: 'Due tomorrow.', today: 'Due today.', overdue: `Overdue since ${due}.` }[when];
  return { key: due, title, body };
}
