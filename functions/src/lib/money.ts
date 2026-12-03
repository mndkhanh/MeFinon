/**
 * Money helpers. All stored amounts are integer minor units of an ISO-4217 currency.
 * VND has 0 decimals, USD has 2, etc.
 */

const ZERO_DECIMAL = new Set(['VND', 'JPY', 'KRW', 'IDR', 'CLP', 'ISK', 'KHR', 'LAK']);
const THREE_DECIMAL = new Set(['BHD', 'KWD', 'OMR', 'JOD', 'TND']);

export function currencyDecimals(currency: string): number {
  const c = currency.toUpperCase();
  if (ZERO_DECIMAL.has(c)) return 0;
  if (THREE_DECIMAL.has(c)) return 3;
  return 2;
}

/** Converts a major-unit amount (e.g. 12.5 USD) to integer minor units (1250). */
export function toMinor(amount: number, currency: string): number {
  const factor = 10 ** currencyDecimals(currency);
  return Math.round(amount * factor);
}

export function fromMinor(minor: number, currency: string): number {
  return minor / 10 ** currencyDecimals(currency);
}

const SUFFIX_MULTIPLIER: Record<string, number> = {
  k: 1_000,
  K: 1_000,
  nghìn: 1_000,
  ngàn: 1_000,
  tr: 1_000_000,
  triệu: 1_000_000,
  m: 1_000_000,
  M: 1_000_000,
  tỷ: 1_000_000_000,
  ty: 1_000_000_000,
  b: 1_000_000_000,
};

/**
 * Parses a human-written amount into a major-unit number.
 * Handles Vietnamese conventions: "45k", "45.000", "45.000đ", "1,2tr", "1tr2", "2 triệu",
 * and Western ones: "12.50", "$1,234.56".
 * Returns null when nothing sensible can be parsed.
 */
export function parseAmountText(raw: string, currency = 'VND'): number | null {
  let s = raw.trim().replace(/\s+/g, '');
  s = s.replace(/[₫đ$€£¥]|vnd|usd|dong|đồng/gi, '');
  if (!s) return null;

  // "1tr2" => 1.2tr, "2k5" => 2.5k
  const compound = s.match(/^(\d+)(tr|k|m|tỷ|ty)(\d+)$/i);
  if (compound) {
    const [, whole, suffix, frac] = compound;
    const mult = SUFFIX_MULTIPLIER[suffix.toLowerCase()] ?? SUFFIX_MULTIPLIER[suffix];
    return Number(`${whole}.${frac}`) * mult;
  }

  const m = s.match(/^([\d.,]+)(k|K|nghìn|ngàn|tr|triệu|m|M|tỷ|ty|b)?$/);
  if (!m) return null;
  const [, num, suffix] = m;
  const value = parseNumber(num, suffix ? 'VND' : currency, Boolean(suffix));
  if (value == null) return null;
  return suffix ? value * (SUFFIX_MULTIPLIER[suffix] ?? 1) : value;
}

/**
 * Decides whether "." and "," are thousands separators or decimal marks.
 * For zero-decimal currencies (VND) without a suffix, both are treated as grouping.
 */
function parseNumber(num: string, currency: string, hasSuffix: boolean): number | null {
  const dots = (num.match(/\./g) ?? []).length;
  const commas = (num.match(/,/g) ?? []).length;
  let normalized: string;

  if (dots && commas) {
    // The last separator is the decimal mark: "1.234,56" or "1,234.56"
    const decimalIsComma = num.lastIndexOf(',') > num.lastIndexOf('.');
    normalized = decimalIsComma ? num.replace(/\./g, '').replace(',', '.') : num.replace(/,/g, '');
  } else if (dots || commas) {
    const sep = dots ? '.' : ',';
    const count = dots || commas;
    const after = num.split(sep).pop() ?? '';
    const looksGrouped = count > 1 || (after.length === 3 && !hasSuffix);
    if (looksGrouped || (currencyDecimals(currency) === 0 && !hasSuffix)) {
      normalized = num.split(sep).join('');
    } else {
      normalized = num.replace(sep, '.');
    }
  } else {
    normalized = num;
  }
  const value = Number(normalized);
  return Number.isFinite(value) ? value : null;
}

/** True when two minor-unit totals agree within a tolerance (default 1% or 1 major unit). */
export function approxEqualMinor(a: number, b: number, currency: string): boolean {
  const unit = 10 ** currencyDecimals(currency);
  const tolerance = Math.max(unit, Math.abs(b) * 0.01);
  return Math.abs(a - b) <= tolerance;
}
