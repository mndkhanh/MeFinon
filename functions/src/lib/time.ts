/** Offset in minutes of `timeZone` from UTC at the given instant (e.g. +420 for Asia/Ho_Chi_Minh). */
export function tzOffsetMinutes(at: Date, timeZone: string): number {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone,
    hourCycle: 'h23',
    year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', second: '2-digit',
  }).formatToParts(at);
  const get = (t: string) => Number(parts.find((p) => p.type === t)?.value);
  const asUtc = Date.UTC(get('year'), get('month') - 1, get('day'), get('hour'), get('minute'), get('second'));
  return Math.round((asUtc - at.getTime()) / 60000);
}

/**
 * Interprets an ISO date or date-time without offset as wall-clock time in `timeZone`.
 * Strings that already carry an offset/Z are parsed as-is. Returns null if unparseable.
 */
export function localToInstant(local: string | null | undefined, timeZone: string): Date | null {
  if (!local) return null;
  const s = local.trim();
  if (/[zZ]|[+-]\d{2}:?\d{2}$/.test(s)) {
    const d = new Date(s);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  const m = s.match(/^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2}))?)?/);
  if (!m) return null;
  const [, y, mo, d, h = '12', mi = '00', se = '00'] = m;
  const guess = Date.UTC(+y, +mo - 1, +d, +h, +mi, +se);
  const offset = tzOffsetMinutes(new Date(guess), timeZone);
  return new Date(guess - offset * 60000);
}

/** "yyyy-MM" month key of an instant in the user's timezone. */
export function monthKey(at: Date, timeZone: string): string {
  const local = new Date(at.getTime() + tzOffsetMinutes(at, timeZone) * 60000);
  return `${local.getUTCFullYear()}-${String(local.getUTCMonth() + 1).padStart(2, '0')}`;
}

/** Wall-clock "now" in the user's timezone, formatted for prompts. */
export function localNowString(timeZone: string, now = new Date()): string {
  const local = new Date(now.getTime() + tzOffsetMinutes(now, timeZone) * 60000);
  const weekday = new Intl.DateTimeFormat('en-US', { timeZone, weekday: 'long' }).format(now);
  return `${local.toISOString().slice(0, 19)} (${weekday}, ${timeZone})`;
}

/** First instant of the month `yyyy-MM` in `timeZone`, and of the following month. */
export function monthRange(key: string, timeZone: string): { start: Date; end: Date } {
  const [y, m] = key.split('-').map(Number);
  const start = localToInstant(`${key}-01T00:00:00`, timeZone)!;
  const ny = m === 12 ? y + 1 : y;
  const nm = m === 12 ? 1 : m + 1;
  const end = localToInstant(`${ny}-${String(nm).padStart(2, '0')}-01T00:00:00`, timeZone)!;
  return { start, end };
}

export function addMonths(key: string, delta: number): string {
  const [y, m] = key.split('-').map(Number);
  const idx = y * 12 + (m - 1) + delta;
  return `${Math.floor(idx / 12)}-${String((idx % 12) + 1).padStart(2, '0')}`;
}
