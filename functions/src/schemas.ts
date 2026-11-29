import { z } from 'genkit';

/** What the model must return for a receipt / invoice photo. Amounts are major units. */
export const ReceiptModelOutput = z.object({
  isReceipt: z.boolean().describe('false if the image is not a receipt, invoice or bill'),
  merchant: z.string().nullable(),
  merchantAddress: z.string().nullable(),
  occurredAt: z.string().nullable().describe('ISO-8601 local date-time printed on the receipt, e.g. 2026-11-29T08:15:00'),
  currency: z.string().describe('ISO-4217 code; VND when amounts look like Vietnamese dong'),
  subtotal: z.number().nullable(),
  tax: z.number().nullable(),
  tip: z.number().nullable(),
  total: z.number().nullable(),
  paymentMethod: z.enum(['cash', 'card', 'ewallet', 'bank', 'unknown']),
  lineItems: z.array(
    z.object({
      name: z.string(),
      qty: z.number().nullable(),
      unitPrice: z.number().nullable(),
      total: z.number().nullable(),
    }),
  ),
  suggestedCategory: z.string().nullable().describe('Exactly one of the provided category names, or null'),
  language: z.string().describe('ISO-639-1 language of the receipt'),
  confidence: z.object({
    overall: z.number().min(0).max(1),
    total: z.number().min(0).max(1),
    date: z.number().min(0).max(1),
    merchant: z.number().min(0).max(1),
  }),
});
export type ReceiptModelOutput = z.infer<typeof ReceiptModelOutput>;

/** Bank/e-wallet history screenshot: multiple transactions. */
export const ScreenshotModelOutput = z.object({
  source: z.string().nullable().describe('App or bank name visible in the screenshot, e.g. MoMo, Vietcombank'),
  transactions: z.array(
    z.object({
      type: z.enum(['expense', 'income']),
      amount: z.number().describe('Positive major-unit amount'),
      currency: z.string(),
      counterparty: z.string().nullable().describe('Merchant or person'),
      description: z.string().nullable(),
      occurredAt: z.string().nullable().describe('ISO-8601 local date-time'),
      suggestedCategory: z.string().nullable(),
      confidence: z.number().min(0).max(1),
    }),
  ),
});
export type ScreenshotModelOutput = z.infer<typeof ScreenshotModelOutput>;

export const QuickAddModelOutput = z.object({
  type: z.enum(['expense', 'income', 'transfer']),
  amountText: z.string().describe('The amount exactly as the user wrote it, e.g. "45k", "1tr2", "12.50"'),
  currency: z.string().nullable().describe('ISO-4217 if stated, else null'),
  merchant: z.string().nullable(),
  note: z.string().nullable(),
  suggestedCategory: z.string().nullable(),
  accountHint: z.string().nullable().describe('Account name the user mentioned (cash, momo, vcb...), or null'),
  toAccountHint: z.string().nullable(),
  occurredAt: z.string().nullable().describe('ISO-8601 local date-time resolved against "now"; null if not mentioned'),
  debt: z
    .object({
      action: z.enum(['lend', 'borrow', 'repaid_to_me', 'repay']).describe(
        'lend: user gives/lends money to the person; borrow: user borrows/receives a loan; repaid_to_me: the person pays the user back; repay: the user pays the person back',
      ),
      person: z.string().describe("The other person's name as written"),
    })
    .nullable()
    .describe('Only when money is lent, borrowed or repaid between the user and another person; else null'),
  confidence: z.number().min(0).max(1),
});
export type QuickAddModelOutput = z.infer<typeof QuickAddModelOutput>;

/** Normalized draft returned to the client for review. Amounts are integer minor units. */
export const DraftTransaction = z.object({
  type: z.enum(['expense', 'income', 'transfer']),
  amountMinor: z.number().int(),
  currency: z.string(),
  merchant: z.string().nullable(),
  merchantNormalized: z.string().nullable(),
  categoryId: z.string().nullable(),
  accountId: z.string().nullable(),
  toAccountId: z.string().nullable(),
  occurredAt: z.string().describe('ISO-8601 instant'),
  note: z.string().nullable(),
  taxMinor: z.number().int().nullable(),
  tipMinor: z.number().int().nullable(),
  lineItems: z.array(
    z.object({ name: z.string(), qty: z.number(), unitPriceMinor: z.number().int().nullable(), totalMinor: z.number().int() }),
  ),
  paymentMethod: z.string().nullable(),
  confidence: z.number(),
  lowConfidenceFields: z.array(z.string()),
  duplicateOfTxId: z.string().nullable(),
  categorySource: z.enum(['rule', 'ai', 'none']),
  /** Debt with someone not tracked yet: the app creates this person on save, on the null side. */
  newPerson: z.object({ name: z.string(), side: z.enum(['from', 'to']) }).nullable().optional(),
});
export type DraftTransaction = z.infer<typeof DraftTransaction>;

export const ExtractionResult = z.object({
  receiptId: z.string(),
  kind: z.enum(['receipt', 'screenshot']),
  model: z.string(),
  promptVersion: z.string(),
  drafts: z.array(DraftTransaction),
  warnings: z.array(z.string()),
});
export type ExtractionResult = z.infer<typeof ExtractionResult>;

export const ChartSpec = z.object({
  type: z.enum(['bar', 'line', 'donut']),
  title: z.string(),
  currency: z.string(),
  series: z.array(z.object({ label: z.string(), valueMinor: z.number() })),
});
export type ChartSpec = z.infer<typeof ChartSpec>;
