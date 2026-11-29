/**
 * Receipt-extraction eval (spec §6.5). Runs the production prompt + normalization against
 * labelled receipts and scores total / date / merchant accuracy per model.
 *
 *   GEMINI_API_KEY=... [ANTHROPIC_API_KEY=sk-...] npm run eval -- googleai/gemini-2.5-flash anthropic/claude-sonnet-5-5
 *
 * Dataset: functions/eval/receipts/<name>.jpg|png + <name>.json
 *   { "merchant": "Highlands Coffee", "date": "2026-11-29", "total": 99000, "currency": "VND" }
 * Exits non-zero when any model scores below the threshold (default 0.9, EVAL_THRESHOLD).
 */
import { readdirSync, readFileSync, existsSync } from 'node:fs';
import { extname, join, resolve } from 'node:path';
import { ai } from '../genkit.js';
import { receiptPrompt } from '../prompts/index.js';
import { ReceiptModelOutput } from '../schemas.js';
import { receiptToDraft } from '../lib/normalize.js';
import { normalizeMerchant } from '../lib/merchant.js';
import { localNowString } from '../lib/time.js';
import { toMinor } from '../lib/money.js';
import type { UserContext } from '../lib/userContext.js';

const DIR = resolve(__dirname, '../../eval/receipts');
const TZ = 'Asia/Ho_Chi_Minh';
const THRESHOLD = Number(process.env.EVAL_THRESHOLD ?? 0.9);

const ctx: UserContext = {
  uid: 'eval', baseCurrency: 'VND', timezone: TZ, locale: 'vi-VN',
  categories: ['Food & Drinks', 'Groceries', 'Transport', 'Shopping', 'Bills & Utilities', 'Health', 'Entertainment', 'Other']
    .map((name, i) => ({ id: `c${i}`, name, kind: 'expense' as const })),
  accounts: [],
};

interface Truth { merchant: string; date: string; total: number; currency?: string }

function cases() {
  if (!existsSync(DIR)) return [];
  return readdirSync(DIR)
    .filter((f) => ['.jpg', '.jpeg', '.png', '.webp'].includes(extname(f).toLowerCase()))
    .map((f) => {
      const base = f.slice(0, -extname(f).length);
      const truthPath = join(DIR, `${base}.json`);
      if (!existsSync(truthPath)) return null;
      return { name: base, image: join(DIR, f), truth: JSON.parse(readFileSync(truthPath, 'utf8')) as Truth };
    })
    .filter((c): c is NonNullable<typeof c> => c !== null);
}

function localDate(iso: string): string {
  const d = new Date(iso);
  const day = new Intl.DateTimeFormat('en-CA', { timeZone: TZ, year: 'numeric', month: '2-digit', day: '2-digit' }).format(d);
  return day;
}

async function evalModel(model: string, all: ReturnType<typeof cases>) {
  let total = 0, date = 0, merchant = 0, allThree = 0, ms = 0, errors = 0;
  const failures: string[] = [];
  for (const c of all) {
    const ext = extname(c.image).slice(1).toLowerCase();
    const contentType = ext === 'png' ? 'image/png' : ext === 'webp' ? 'image/webp' : 'image/jpeg';
    const media = { media: { url: `data:${contentType};base64,${readFileSync(c.image).toString('base64')}`, contentType } };
    const started = Date.now();
    try {
      const { output } = await ai.generate({
        model,
        prompt: [{ text: receiptPrompt(ctx.categories.map((x) => x.name), 'VND', localNowString(TZ)) }, media],
        output: { schema: ReceiptModelOutput },
        config: { temperature: 0 },
      });
      ms += Date.now() - started;
      if (!output) throw new Error('no output');
      const { draft } = receiptToDraft(output, ctx);
      const cur = c.truth.currency ?? 'VND';
      const okTotal = draft.currency === cur && draft.amountMinor === toMinor(c.truth.total, cur);
      const okDate = localDate(draft.occurredAt) === c.truth.date;
      const want = normalizeMerchant(c.truth.merchant) ?? '';
      const got = draft.merchantNormalized ?? '';
      const okMerchant = !!want && !!got && (got.includes(want) || want.includes(got));
      total += +okTotal; date += +okDate; merchant += +okMerchant; allThree += +(okTotal && okDate && okMerchant);
      if (!(okTotal && okDate && okMerchant)) {
        failures.push(`  ${c.name}: total ${okTotal ? 'ok' : `${draft.amountMinor}≠${c.truth.total}`}, date ${okDate ? 'ok' : `${localDate(draft.occurredAt)}≠${c.truth.date}`}, merchant ${okMerchant ? 'ok' : `"${draft.merchant}"≠"${c.truth.merchant}"`}`);
      }
    } catch (e) {
      errors++;
      failures.push(`  ${c.name}: ERROR ${e instanceof Error ? e.message : e}`);
    }
  }
  const n = all.length;
  return { model, n, total: total / n, date: date / n, merchant: merchant / n, allThree: allThree / n, avgMs: Math.round(ms / Math.max(1, n - errors)), errors, failures };
}

async function main() {
  const models = process.argv.slice(2);
  if (!models.length) models.push(process.env.AI_MODEL_EXTRACT ?? 'googleai/gemini-2.5-flash');
  const all = cases();
  if (!all.length) {
    console.error(`No labelled receipts in ${DIR}. Add <name>.jpg + <name>.json (see eval/README.md).`);
    process.exit(2);
  }
  const pct = (v: number) => `${(v * 100).toFixed(1)}%`;
  let failed = false;
  console.log(`Evaluating ${all.length} receipts, threshold ${pct(THRESHOLD)}\n`);
  for (const m of models) {
    const r = await evalModel(m, all);
    console.log(`${r.model}\n  total ${pct(r.total)} · date ${pct(r.date)} · merchant ${pct(r.merchant)} · all three ${pct(r.allThree)} · avg ${r.avgMs} ms · errors ${r.errors}`);
    if (r.failures.length) console.log(r.failures.join('\n'));
    console.log();
    if (Math.min(r.total, r.date, r.merchant) < THRESHOLD) failed = true;
  }
  process.exit(failed ? 1 : 0);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
