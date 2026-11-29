import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { z } from 'genkit';
import { ai, aiSecrets } from '../genkit.js';
import { getAiConfig } from '../config.js';
import { storage, userRef } from '../lib/admin.js';
import { findDuplicate, loadUserContext, merchantRuleCategory } from '../lib/userContext.js';
import { receiptToDraft, screenshotToDrafts } from '../lib/normalize.js';
import { localNowString } from '../lib/time.js';
import { PROMPT_VERSION, receiptPrompt, screenshotPrompt } from '../prompts/index.js';
import { ExtractionResult, ReceiptModelOutput, ScreenshotModelOutput, type DraftTransaction } from '../schemas.js';
import { callableOptions, requireUid } from './common.js';

const ExtractInput = z.object({ uid: z.string(), receiptId: z.string() });

/**
 * Receipt / screenshot extraction (spec §6.1).
 * Image in Storage -> model with strict schema -> deterministic validation & enrichment -> drafts.
 * Nothing is written to the ledger here; the user confirms drafts on the review screen.
 */
export const extractFlow = ai.defineFlow(
  { name: 'extract', inputSchema: ExtractInput, outputSchema: ExtractionResult },
  async ({ uid, receiptId }) => {
    const receiptRef = userRef(uid).collection('receipts').doc(receiptId);
    const snap = await receiptRef.get();
    if (!snap.exists) throw new HttpsError('not-found', 'Receipt not found');
    const receipt = snap.data()!;
    const paths = [receipt.storagePath as string, ...((receipt.extraPaths as string[] | undefined) ?? [])].slice(0, 5);
    if (!paths.every((p) => typeof p === 'string' && p.startsWith(`users/${uid}/`))) {
      throw new HttpsError('permission-denied', 'Bad storage path');
    }
    const kind: 'receipt' | 'screenshot' = receipt.kind === 'screenshot' ? 'screenshot' : 'receipt';

    await receiptRef.update({ status: 'processing', updatedAt: FieldValue.serverTimestamp() });

    try {
      const [cfg, ctx] = await Promise.all([getAiConfig(), loadUserContext(uid)]);
      const now = localNowString(ctx.timezone);
      const categoryNames = ctx.categories.map((c) => c.name);
      // Multi-page receipts: every page goes to the model as its own image part.
      const media = await Promise.all(
        paths.map(async (path) => {
          const file = storage.bucket().file(path);
          const [[bytes], [meta]] = await Promise.all([file.download(), file.getMetadata()]);
          const contentType = (meta.contentType as string) || 'image/jpeg';
          return { media: { url: `data:${contentType};base64,${bytes.toString('base64')}`, contentType } };
        }),
      );

      const warnings: string[] = [];
      let drafts: DraftTransaction[];

      if (kind === 'receipt') {
        const { output } = await ai.generate({
          model: cfg.modelExtract,
          prompt: [{ text: receiptPrompt(ctx.categories.filter((c) => c.kind === 'expense').map((c) => c.name), ctx.baseCurrency, now) }, ...media],
          output: { schema: ReceiptModelOutput },
          config: { temperature: 0 },
        });
        if (!output) throw new Error('Model returned no structured output');
        const r = receiptToDraft(output, ctx);
        warnings.push(...r.warnings);
        drafts = [r.draft];
      } else {
        const { output } = await ai.generate({
          model: cfg.modelExtract,
          prompt: [{ text: screenshotPrompt(categoryNames, ctx.baseCurrency, now) }, ...media],
          output: { schema: ScreenshotModelOutput },
          config: { temperature: 0 },
        });
        if (!output) throw new Error('Model returned no structured output');
        drafts = screenshotToDrafts(output, ctx);
        if (!drafts.length) warnings.push('No transactions found in the screenshot.');
      }

      await enrichDrafts(uid, drafts);

      const result: ExtractionResult = {
        receiptId, kind, model: cfg.modelExtract, promptVersion: PROMPT_VERSION, drafts, warnings,
      };
      await receiptRef.update({
        status: 'extracted',
        extraction: result,
        error: FieldValue.delete(),
        updatedAt: FieldValue.serverTimestamp(),
      });
      return result;
    } catch (err) {
      console.error('extract failed', { uid, receiptId, err });
      await receiptRef.update({
        status: 'failed',
        error: err instanceof Error ? err.message : String(err),
        updatedAt: FieldValue.serverTimestamp(),
      });
      throw err instanceof HttpsError ? err : new HttpsError('internal', 'Extraction failed; enter the details manually.');
    }
  },
);

/** Applies learned merchant rules (they override AI) and flags likely duplicates. */
export async function enrichDrafts(uid: string, drafts: DraftTransaction[]): Promise<void> {
  await Promise.all(
    drafts.map(async (d) => {
      const ruleCat = await merchantRuleCategory(uid, d.merchantNormalized);
      if (ruleCat) {
        d.categoryId = ruleCat;
        d.categorySource = 'rule';
        d.lowConfidenceFields = d.lowConfidenceFields.filter((f) => f !== 'categoryId');
      }
      if (d.amountMinor > 0) {
        d.duplicateOfTxId = await findDuplicate(uid, d.amountMinor, new Date(d.occurredAt), d.merchantNormalized);
      }
    }),
  );
}

export const extractReceipt = onCall(
  { ...callableOptions, secrets: aiSecrets, timeoutSeconds: 120, memory: '1GiB' },
  async (req) => {
    const uid = requireUid(req);
    const receiptId = z.string().min(1).max(128).safeParse(req.data?.receiptId);
    if (!receiptId.success) throw new HttpsError('invalid-argument', 'receiptId is required');
    return extractFlow({ uid, receiptId: receiptId.data });
  },
);
