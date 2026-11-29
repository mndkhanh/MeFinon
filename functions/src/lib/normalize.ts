import type { DraftTransaction, QuickAddModelOutput, ReceiptModelOutput, ScreenshotModelOutput } from '../schemas.js';
import { approxEqualMinor, parseAmountText, toMinor } from './money.js';
import { normalizeMerchant } from './merchant.js';
import { localToInstant } from './time.js';
import { accountIdByHint, categoryIdByName, defaultOwnAccountId, personIdByName, type UserContext } from './userContext.js';

/**
 * Deterministic post-processing of model output. The model reads; this code decides.
 * Pure functions (no I/O) so they are unit-testable; rules and duplicates are applied by the caller.
 */

const LOW = 0.7;

function iso(d: Date | null, fallback: Date): string {
  return (d ?? fallback).toISOString();
}

function currencyOr(c: string | null | undefined, fallback: string): string {
  const v = (c ?? '').trim().toUpperCase();
  return /^[A-Z]{3}$/.test(v) ? v : fallback;
}

export function receiptToDraft(out: ReceiptModelOutput, ctx: UserContext, now = new Date()): {
  draft: DraftTransaction;
  warnings: string[];
} {
  const warnings: string[] = [];
  const currency = currencyOr(out.currency, ctx.baseCurrency);
  const minor = (v: number | null) => (v == null ? null : toMinor(Math.abs(v), currency));

  const lineItems = out.lineItems
    .filter((li) => li.name.trim())
    .map((li) => {
      const qty = li.qty && li.qty > 0 ? li.qty : 1;
      const unit = minor(li.unitPrice);
      const total = minor(li.total) ?? (unit != null ? Math.round(unit * qty) : 0);
      return { name: li.name.trim(), qty, unitPriceMinor: unit, totalMinor: total };
    });

  const taxMinor = minor(out.tax);
  const tipMinor = minor(out.tip);
  const itemsSum = lineItems.reduce((s, li) => s + li.totalMinor, 0);
  let totalMinor = minor(out.total);
  const low = new Set<string>();

  if (totalMinor == null || totalMinor === 0) {
    if (itemsSum > 0) {
      totalMinor = itemsSum + (taxMinor ?? 0) + (tipMinor ?? 0);
      warnings.push('Total not found; computed from line items.');
    } else {
      totalMinor = 0;
      warnings.push('Total not found.');
    }
    low.add('amount');
  } else if (lineItems.length && itemsSum > 0) {
    const subtotalMinor = minor(out.subtotal);
    const withExtras = itemsSum + (taxMinor ?? 0) + (tipMinor ?? 0);
    const extras = (taxMinor ?? 0) + (tipMinor ?? 0);
    const ok = approxEqualMinor(withExtras, totalMinor, currency)
      || approxEqualMinor(itemsSum, totalMinor, currency) // tax-inclusive prices
      || (subtotalMinor != null
        && approxEqualMinor(itemsSum, subtotalMinor, currency)
        && (approxEqualMinor(subtotalMinor + extras, totalMinor, currency) || approxEqualMinor(subtotalMinor, totalMinor, currency)));
    if (!ok) {
      warnings.push('Line items do not add up to the total.');
      low.add('amount');
      low.add('lineItems');
    }
  }

  const occurred = localToInstant(out.occurredAt, ctx.timezone);
  if (!occurred) {
    warnings.push('Date not found; using now.');
    low.add('occurredAt');
  } else if (occurred.getTime() > now.getTime() + 24 * 3600 * 1000) {
    warnings.push('Date is in the future; please check.');
    low.add('occurredAt');
  }

  if (out.confidence.total < LOW) low.add('amount');
  if (out.confidence.date < LOW) low.add('occurredAt');
  if (out.confidence.merchant < LOW || !out.merchant) low.add('merchant');
  if (!out.isReceipt) warnings.push('This does not look like a receipt.');

  const categoryId = categoryIdByName(ctx, out.suggestedCategory, 'expense');
  if (!categoryId) low.add('categoryId');

  const paymentAccountType: Record<string, string> = { cash: 'cash', card: 'credit_card', ewallet: 'ewallet', bank: 'bank' };
  const accountId = ctx.accounts.find((a) => a.type === paymentAccountType[out.paymentMethod])?.id ?? null;

  return {
    warnings,
    draft: {
      type: 'expense',
      amountMinor: totalMinor,
      currency,
      merchant: out.merchant?.trim() || null,
      merchantNormalized: normalizeMerchant(out.merchant),
      categoryId,
      accountId,
      toAccountId: null,
      occurredAt: iso(occurred, now),
      note: null,
      taxMinor,
      tipMinor,
      lineItems,
      paymentMethod: out.paymentMethod,
      confidence: out.confidence.overall,
      lowConfidenceFields: [...low],
      duplicateOfTxId: null,
      categorySource: categoryId ? 'ai' : 'none',
    },
  };
}

export function screenshotToDrafts(out: ScreenshotModelOutput, ctx: UserContext, now = new Date()): DraftTransaction[] {
  const accountId = accountIdByHint(ctx, out.source);
  return out.transactions
    .filter((t) => t.amount && Math.abs(t.amount) > 0)
    .map((t) => {
      const currency = currencyOr(t.currency, ctx.baseCurrency);
      const occurred = localToInstant(t.occurredAt, ctx.timezone);
      const categoryId = categoryIdByName(ctx, t.suggestedCategory, t.type);
      const low: string[] = [];
      if (t.confidence < LOW) low.push('amount');
      if (!occurred) low.push('occurredAt');
      if (!categoryId) low.push('categoryId');
      return {
        type: t.type,
        amountMinor: toMinor(Math.abs(t.amount), currency),
        currency,
        merchant: t.counterparty?.trim() || null,
        merchantNormalized: normalizeMerchant(t.counterparty),
        categoryId,
        accountId,
        toAccountId: null,
        occurredAt: iso(occurred, now),
        note: t.description?.trim() || null,
        taxMinor: null,
        tipMinor: null,
        lineItems: [],
        paymentMethod: null,
        confidence: t.confidence,
        lowConfidenceFields: low,
        duplicateOfTxId: null,
        categorySource: categoryId ? 'ai' : 'none',
      } satisfies DraftTransaction;
    });
}

export function quickAddToDraft(out: QuickAddModelOutput, ctx: UserContext, now = new Date()): {
  draft: DraftTransaction;
  warnings: string[];
} {
  const warnings: string[] = [];
  const currency = currencyOr(out.currency, ctx.baseCurrency);
  const major = parseAmountText(out.amountText, currency);
  const low: string[] = [];
  if (major == null) {
    warnings.push(`Could not read the amount "${out.amountText}".`);
    low.push('amount');
  }
  const occurred = localToInstant(out.occurredAt, ctx.timezone);
  if (out.confidence < LOW) low.push('type');
  let type = out.type;
  let categoryId: string | null;
  let accountId: string | null;
  let toAccountId: string | null;
  let newPerson: DraftTransaction['newPerson'] = null;
  const debt = out.debt?.person?.trim() ? out.debt : null;

  if (debt) {
    // Debts are transfers between the user's money and the person (spec §5: person accounts).
    type = 'transfer';
    categoryId = null;
    const personId = personIdByName(ctx, debt.person);
    const ownHint = accountIdByHint(ctx, out.accountHint ?? out.toAccountHint);
    const own = (ownHint && ownHint !== personId ? ownHint : null) ?? defaultOwnAccountId(ctx);
    const gave = debt.action === 'lend' || debt.action === 'repay';
    accountId = gave ? own : personId;
    toAccountId = gave ? personId : own;
    if (!personId) newPerson = { name: debt.person.trim().slice(0, 60), side: gave ? 'to' : 'from' };
  } else {
    const kind = out.type === 'income' ? 'income' : 'expense';
    categoryId = out.type === 'transfer' ? null : categoryIdByName(ctx, out.suggestedCategory, kind);
    if (!categoryId && out.type !== 'transfer') low.push('categoryId');
    accountId = accountIdByHint(ctx, out.accountHint) ?? defaultOwnAccountId(ctx);
    toAccountId = out.type === 'transfer' ? accountIdByHint(ctx, out.toAccountHint) : null;
    if (out.type === 'transfer' && !toAccountId) low.push('toAccountId');
  }

  return {
    warnings,
    draft: {
      type,
      amountMinor: major == null ? 0 : toMinor(Math.abs(major), currency),
      currency,
      merchant: out.merchant?.trim() || null,
      merchantNormalized: normalizeMerchant(out.merchant),
      categoryId,
      accountId,
      toAccountId,
      occurredAt: iso(occurred, now),
      note: out.note?.trim() || null,
      taxMinor: null,
      tipMinor: null,
      lineItems: [],
      paymentMethod: null,
      confidence: out.confidence,
      lowConfidenceFields: low,
      duplicateOfTxId: null,
      categorySource: categoryId ? 'ai' : 'none',
      newPerson,
    },
  };
}
