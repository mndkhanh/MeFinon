import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { z } from 'genkit';
import { ai, aiSecrets } from '../genkit.js';
import { getAiConfig } from '../config.js';
import { loadUserContext, ownAccounts } from '../lib/userContext.js';
import { quickAddToDraft } from '../lib/normalize.js';
import { localNowString } from '../lib/time.js';
import { PROMPT_VERSION, quickAddPrompt } from '../prompts/index.js';
import { DraftTransaction, QuickAddModelOutput } from '../schemas.js';
import { enrichDrafts } from './extract.js';
import { callableOptions, requireUid } from './common.js';

const QuickAddResult = z.object({
  draft: DraftTransaction,
  warnings: z.array(z.string()),
  model: z.string(),
  promptVersion: z.string(),
});

/** Natural-language quick add (spec §6.2): "cà phê 45k sáng nay" -> draft transaction. */
export const quickAddFlow = ai.defineFlow(
  { name: 'quickAdd', inputSchema: z.object({ uid: z.string(), text: z.string() }), outputSchema: QuickAddResult },
  async ({ uid, text }) => {
    const [cfg, ctx] = await Promise.all([getAiConfig(), loadUserContext(uid)]);
    const { output } = await ai.generate({
      model: cfg.modelQuickAdd,
      system: quickAddPrompt(
        ctx.categories.map((c) => c.name),
        ownAccounts(ctx).map((a) => a.name),
        ctx.baseCurrency,
        localNowString(ctx.timezone),
        ctx.accounts.filter((a) => a.type === 'person').map((a) => a.name),
      ),
      prompt: text,
      output: { schema: QuickAddModelOutput },
      config: { temperature: 0 },
    });
    if (!output) throw new HttpsError('internal', 'Could not understand that; try rephrasing.');
    const { draft, warnings } = quickAddToDraft(output, ctx);
    await enrichDrafts(uid, [draft]);
    return { draft, warnings, model: cfg.modelQuickAdd, promptVersion: PROMPT_VERSION };
  },
);

export const parseQuickAdd = onCall({ ...callableOptions, secrets: aiSecrets, timeoutSeconds: 60 }, async (req) => {
  const uid = requireUid(req);
  const text = z.string().trim().min(1).max(500).safeParse(req.data?.text);
  if (!text.success) throw new HttpsError('invalid-argument', 'text is required (max 500 chars)');
  return quickAddFlow({ uid, text: text.data });
});
