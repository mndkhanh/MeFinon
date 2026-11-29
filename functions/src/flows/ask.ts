import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { z, type MessageData } from 'genkit';
import { ai, aiSecrets } from '../genkit.js';
import { getAiConfig } from '../config.js';
import { userRef } from '../lib/admin.js';
import { loadUserContext, type UserContext } from '../lib/userContext.js';
import { localNowString } from '../lib/time.js';
import { CHAT_SYSTEM } from '../prompts/index.js';
import { ChartSpec } from '../schemas.js';
import * as fin from '../tools/finance.js';
import { callableOptions, requireUid } from './common.js';

/**
 * Ask MeFinon (spec §6.3): Q&A + what-if planning over the user's data via tool calling.
 * Tools are deterministic and uid-scoped; the model only chooses tools and explains results.
 */

const ctxCache = new Map<string, { ctx: UserContext; at: number }>();
async function userCtx(uid: string): Promise<UserContext> {
  const hit = ctxCache.get(uid);
  if (hit && Date.now() - hit.at < 30_000) return hit.ctx;
  const ctx = await loadUserContext(uid);
  ctxCache.set(uid, { ctx, at: Date.now() });
  return ctx;
}
function uidOf(context: Record<string, any> | undefined): string {
  const uid = context?.mefinonUid;
  if (typeof uid !== 'string' || !uid) throw new Error('Tool called without user context');
  return uid;
}

const Month = z.string().regex(/^\d{4}-\d{2}$/).describe('yyyy-MM');

const getMonthlySummary = ai.defineTool(
  {
    name: 'getMonthlySummary',
    description: 'Income, spending and net per month for a range of months (inclusive).',
    inputSchema: z.object({ fromMonth: Month, toMonth: Month }),
  },
  async ({ fromMonth, toMonth }, { context }) => {
    const ctx = await userCtx(uidOf(context));
    const rows = await fin.monthlyStats(ctx, fromMonth, toMonth);
    return { currency: ctx.baseCurrency, months: rows.map(({ byCategory: _b, ...r }) => r) };
  },
);

const getSpendingByCategory = ai.defineTool(
  {
    name: 'getSpendingByCategory',
    description: 'Spending per category for a month range (inclusive), sorted by amount.',
    inputSchema: z.object({ fromMonth: Month, toMonth: Month }),
  },
  async ({ fromMonth, toMonth }, { context }) => fin.spendingByCategory(await userCtx(uidOf(context)), fromMonth, toMonth),
);

const findTransactions = ai.defineTool(
  {
    name: 'findTransactions',
    description: 'Search transactions. Returns match count, total and up to `limit` rows. Dates are yyyy-MM-dd in the user timezone.',
    inputSchema: z.object({
      fromDate: z.string().optional(),
      toDate: z.string().optional(),
      type: z.enum(['expense', 'income', 'transfer']).optional(),
      categoryName: z.string().optional(),
      merchantContains: z.string().optional(),
      minAmountMinor: z.number().int().optional(),
      maxAmountMinor: z.number().int().optional(),
      limit: z.number().int().min(1).max(50).optional(),
    }),
  },
  async (input, { context }) => fin.findTransactions(await userCtx(uidOf(context)), input),
);

const getBalances = ai.defineTool(
  { name: 'getBalances', description: 'Current balance of each account, net worth and liquid money.', inputSchema: z.object({}) },
  async (_i, { context }) => fin.accountBalances(await userCtx(uidOf(context))),
);

const getDebts = ai.defineTool(
  {
    name: 'getDebts',
    description: 'Money lent to / borrowed from people: who owes the user, whom the user owes, amounts, due dates, overdue flags, totals.',
    inputSchema: z.object({}),
  },
  async (_i, { context }) => fin.debts(await userCtx(uidOf(context))),
);

const getBudgetStatus = ai.defineTool(
  { name: 'getBudgetStatus', description: 'Budget vs spent per category for a month.', inputSchema: z.object({ month: Month }) },
  async ({ month }, { context }) => fin.budgetStatus(await userCtx(uidOf(context)), month),
);

const forecastMonthEnd = ai.defineTool(
  { name: 'forecastMonthEnd', description: 'Forecast total spending at the end of a month (default: current month).', inputSchema: z.object({ month: Month.optional() }) },
  async ({ month }, { context }) => fin.monthEndForecast(await userCtx(uidOf(context)), month),
);

const projectSavings = ai.defineTool(
  {
    name: 'projectSavings',
    description: 'What-if: when will savings reach a target. If monthlyAmountMinor is omitted, uses the average monthly net of the last 3 months.',
    inputSchema: z.object({
      targetMinor: z.number().int().positive(),
      monthlyAmountMinor: z.number().int().optional(),
      startBalanceMinor: z.number().int().optional().describe('Amount already saved; default 0'),
      annualInterestRate: z.number().min(0).max(1).optional().describe('e.g. 0.05 for 5%/year'),
    }),
  },
  async (input, { context }) => fin.savingsProjection(await userCtx(uidOf(context)), input),
);

const checkAffordability = ai.defineTool(
  {
    name: 'checkAffordability',
    description: 'What-if: can the user afford a purchase by a given month, based on liquid balances and average monthly net.',
    inputSchema: z.object({
      amountMinor: z.number().int().positive(),
      byMonth: Month.optional(),
      bufferMinor: z.number().int().optional().describe('Emergency money to keep untouched'),
    }),
  },
  async (input, { context }) => fin.affordabilityCheck(await userCtx(uidOf(context)), input),
);

const getRecurringCharges = ai.defineTool(
  { name: 'getRecurringCharges', description: 'Detected subscriptions and recurring charges.', inputSchema: z.object({}) },
  async (_i, { context }) => ({ recurring: await fin.recurringCharges(await userCtx(uidOf(context))) }),
);

const makeChart = ai.defineTool(
  { name: 'makeChart', description: 'Show a chart under your answer. Call at most once, with numbers taken from tool results.', inputSchema: ChartSpec },
  async () => ({ shown: true }),
);

const TOOLS = [
  getMonthlySummary, getSpendingByCategory, findTransactions, getBalances, getDebts, getBudgetStatus,
  forecastMonthEnd, projectSavings, checkAffordability, getRecurringCharges, makeChart,
];

const AskInput = z.object({ uid: z.string(), chatId: z.string().optional(), message: z.string() });
const AskOutput = z.object({ chatId: z.string(), reply: z.string(), chart: ChartSpec.nullable() });

export const askFlow = ai.defineFlow({ name: 'ask', inputSchema: AskInput, outputSchema: AskOutput }, async ({ uid, chatId, message }) => {
  const [cfg, ctx] = await Promise.all([getAiConfig(), userCtx(uid)]);
  const chatRef = chatId ? userRef(uid).collection('chats').doc(chatId) : userRef(uid).collection('chats').doc();
  const history = chatId
    ? (await chatRef.collection('messages').orderBy('createdAt', 'desc').limit(20).get()).docs.reverse()
    : [];
  const messages: MessageData[] = history.map((d) => ({
    role: d.data().role === 'user' ? 'user' : 'model',
    content: [{ text: d.data().text as string }],
  }));

  const categories = ctx.categories.map((c) => `${c.name} (${c.kind})`).join(', ');
  const system = `${CHAT_SYSTEM}

Now: ${localNowString(ctx.timezone)}. Current month: ${fin.currentMonth(ctx)}. Base currency: ${ctx.baseCurrency}.
User categories: ${categories || 'none yet'}.`;

  const response = await ai.generate({
    model: cfg.modelChat,
    system,
    messages,
    prompt: message,
    tools: TOOLS,
    maxTurns: 8,
    context: { mefinonUid: uid },
    config: { temperature: 0.2 },
  });

  let chart: z.infer<typeof ChartSpec> | null = null;
  for (const m of response.messages) {
    for (const part of m.content) {
      if (part.toolRequest?.name === 'makeChart') {
        const parsed = ChartSpec.safeParse(part.toolRequest.input);
        if (parsed.success) chart = parsed.data;
      }
    }
  }

  const reply = response.text.trim() || 'Sorry, I could not answer that.';
  const batch = userRef(uid).firestore.batch();
  const now = Date.now();
  batch.set(chatRef, {
    ...(chatId ? {} : { title: message.slice(0, 80), createdAt: FieldValue.serverTimestamp() }),
    updatedAt: FieldValue.serverTimestamp(),
    model: cfg.modelChat,
  }, { merge: true });
  batch.set(chatRef.collection('messages').doc(), { role: 'user', text: message, createdAt: Timestamp.fromMillis(now) });
  batch.set(chatRef.collection('messages').doc(), {
    role: 'model', text: reply, chart, createdAt: Timestamp.fromMillis(now + 1),
  });
  await batch.commit();
  return { chatId: chatRef.id, reply, chart };
});

export const askFinances = onCall({ ...callableOptions, secrets: aiSecrets, timeoutSeconds: 120, memory: '512MiB' }, async (req) => {
  const uid = requireUid(req);
  const parsed = z.object({ chatId: z.string().max(128).optional(), message: z.string().trim().min(1).max(2000) }).safeParse(req.data ?? {});
  if (!parsed.success) throw new HttpsError('invalid-argument', 'message is required (max 2000 chars)');
  return askFlow({ uid, ...parsed.data });
});
