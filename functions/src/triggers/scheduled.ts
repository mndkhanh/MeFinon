import { onSchedule } from 'firebase-functions/v2/scheduler';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { onCall } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { ai, aiSecrets } from '../genkit.js';
import { getAiConfig } from '../config.js';
import { db, userRef } from '../lib/admin.js';
import { loadUserContext, type UserContext } from '../lib/userContext.js';
import { stats } from '../lib/projections.js';
import { monthKey } from '../lib/time.js';
import { notifyUser } from '../lib/notify.js';
import { nextDate } from '../lib/recurring.js';
import { debtReminder } from '../lib/debts.js';
import { digestPrompt } from '../prompts/index.js';
import * as fin from '../tools/finance.js';
import { callableOptions, REGION, requireUid } from '../flows/common.js';

const DAY = 86400000;
const TZ = 'Asia/Ho_Chi_Minh';

async function allUserIds(): Promise<string[]> {
  const snap = await db.collection('users').select().get();
  return snap.docs.map((d) => d.id);
}

async function expenseTxSince(uid: string, since: Date) {
  const snap = await userRef(uid).collection('transactions').where('occurredAt', '>=', Timestamp.fromDate(since)).get();
  return snap.docs
    .map((d) => ({ id: d.id, ...d.data() }) as Record<string, any>)
    .filter((t) => t.type === 'expense');
}

/** Facts for the digest, computed in code (spec §6.4). */
export async function digestFacts(ctx: UserContext, now = new Date()) {
  const tx = await expenseTxSince(ctx.uid, new Date(now.getTime() - 35 * DAY));
  const weekStart = now.getTime() - 7 * DAY;
  const lastWeek = tx.filter((t) => t.occurredAt.toMillis() >= weekStart);
  const prior = tx.filter((t) => t.occurredAt.toMillis() < weekStart);
  const weekSpend = lastWeek.reduce((s, t) => s + t.amountBaseMinor, 0);
  const priorWeeklyAvg = Math.round(prior.reduce((s, t) => s + t.amountBaseMinor, 0) / 4);

  const byCat: Record<string, number> = {};
  for (const t of lastWeek) byCat[t.categoryId ?? '_none'] = (byCat[t.categoryId ?? '_none'] ?? 0) + t.amountBaseMinor;
  const topCategories = Object.entries(byCat)
    .sort((a, b) => b[1] - a[1])
    .slice(0, 3)
    .map(([id, v]) => ({ category: fin.categoryName(ctx, id), amountMinor: v }));

  const month = fin.currentMonth(ctx, now);
  const [budgets, forecast, recurring] = await Promise.all([
    fin.budgetStatus(ctx, month),
    fin.monthEndForecast(ctx, month, now),
    fin.recurringCharges(ctx, now),
  ]);
  const anomalies = await anomaliesFor(ctx, lastWeek, now);
  const known = await userRef(ctx.uid).collection('recurringRules').get();
  const knownKeys = new Set(known.docs.map((d) => d.data().merchantNormalized as string));
  const newRecurring = recurring.filter((r) => !knownKeys.has(r.merchantNormalized));

  return {
    currency: ctx.baseCurrency,
    week: { spendMinor: weekSpend, transactions: lastWeek.length, typicalWeekMinor: priorWeeklyAvg, topCategories },
    budgetsAtRisk: budgets.budgets.filter((b) => b.usedPct >= 80),
    monthEnd: { month, spentSoFarMinor: forecast.spentSoFarMinor, forecastMinor: forecast.forecastMinor, typicalMonthMinor: forecast.typicalMonthMinor },
    unusualCharges: anomalies.map((a) => ({ merchant: a.merchant, category: a.category, amountMinor: a.amountMinor, typicalMinor: a.typicalMinor })),
    newRecurring: newRecurring.map((r) => ({ merchant: r.merchant, cadence: r.cadence, amountMinor: r.amountMinor })),
    _newRecurring: newRecurring,
  };
}

/** Expenses far above the usual for their category (mean + 2σ over 90 days, min 5 samples, ≥ 2× mean). */
async function anomaliesFor(ctx: UserContext, candidates: Record<string, any>[], now: Date) {
  if (!candidates.length) return [];
  const history = await expenseTxSince(ctx.uid, new Date(now.getTime() - 90 * DAY));
  const out: { txId: string; merchant: string | null; category: string; amountMinor: number; typicalMinor: number }[] = [];
  for (const t of candidates) {
    const peers = history.filter((h) => h.id !== t.id && (h.categoryId ?? null) === (t.categoryId ?? null)).map((h) => h.amountBaseMinor as number);
    if (peers.length < 5) continue;
    const { mean, sd } = stats(peers);
    if (t.amountBaseMinor > mean + 2 * sd && t.amountBaseMinor >= 2 * mean) {
      out.push({ txId: t.id, merchant: t.merchant ?? null, category: fin.categoryName(ctx, t.categoryId ?? '_none'), amountMinor: t.amountBaseMinor, typicalMinor: Math.round(mean) });
    }
  }
  return out;
}

function fallbackDigest(f: Awaited<ReturnType<typeof digestFacts>>): string {
  const fmt = (v: number) => `${new Intl.NumberFormat('vi-VN').format(v)} ${f.currency === 'VND' ? '₫' : f.currency}`;
  const lines = [
    `Spent ${fmt(f.week.spendMinor)} this week (typical: ${fmt(f.week.typicalWeekMinor)}).`,
    `Month-end forecast: ${fmt(f.monthEnd.forecastMinor)}.`,
    ...f.budgetsAtRisk.map((b) => `${b.category}: ${b.usedPct}% of budget used.`),
    ...f.unusualCharges.map((a) => `Unusual: ${a.merchant ?? a.category} ${fmt(a.amountMinor)} (usually ~${fmt(a.typicalMinor)}).`),
    ...f.newRecurring.map((r) => `Recurring: ${r.merchant} ${fmt(r.amountMinor)} ${r.cadence}.`),
  ];
  return lines.join('\n');
}

export async function runDigest(uid: string, now = new Date()): Promise<string> {
  const ctx = await loadUserContext(uid);
  const facts = await digestFacts(ctx, now);
  const { _newRecurring, ...publicFacts } = facts;

  // Suggest newly detected recurring charges as (inactive) rules the user can enable.
  for (const r of _newRecurring) {
    await userRef(uid).collection('recurringRules').doc(`detected-${r.merchantNormalized}`).set({
      merchant: r.merchant,
      merchantNormalized: r.merchantNormalized,
      amountMinor: r.amountMinor,
      currency: ctx.baseCurrency,
      cadence: r.cadence,
      nextExpectedAt: Timestamp.fromDate(r.nextExpectedAt),
      active: false,
      autoCreate: false,
      source: 'detected',
      createdAt: FieldValue.serverTimestamp(),
    }, { merge: true });
  }

  let body: string;
  try {
    const cfg = await getAiConfig();
    const { text } = await ai.generate({
      model: cfg.modelDigest,
      prompt: digestPrompt(JSON.stringify(publicFacts), ctx.locale.startsWith('vi') ? 'vi' : 'en'),
      config: { temperature: 0.4 },
    });
    body = text.trim() || fallbackDigest(facts);
  } catch (err) {
    console.warn('digest LLM failed; using fallback', err);
    body = fallbackDigest(facts);
  }
  const title = body.split('\n')[0].replace(/^#+\s*|\*\*/g, '').slice(0, 120) || 'Your weekly money digest';
  const id = `digest-${monthKey(now, ctx.timezone)}-${now.toISOString().slice(0, 10)}`;
  await userRef(uid).collection('insights').doc(id).set({
    kind: 'digest', title, body, data: publicFacts, createdAt: FieldValue.serverTimestamp(),
  });
  await notifyUser(uid, title, 'Tap to read your weekly digest', { route: '/insights' });
  return id;
}

/** Monday 08:00 Vietnam time. */
export const weeklyDigest = onSchedule(
  { schedule: 'every monday 08:00', timeZone: TZ, region: REGION, secrets: aiSecrets, timeoutSeconds: 540 },
  async () => {
    for (const uid of await allUserIds()) {
      try {
        await runDigest(uid);
      } catch (err) {
        console.error('weeklyDigest failed', { uid, err });
      }
    }
  },
);

/** "Generate digest now" button in the Insights screen. */
export const generateDigestNow = onCall({ ...callableOptions, secrets: aiSecrets, timeoutSeconds: 120 }, async (req) => {
  const uid = requireUid(req);
  return { insightId: await runDigest(uid) };
});

/** Real-time anomaly + duplicate alert on newly added expenses (F-AI-5). */
export const onTransactionCreated = onDocumentCreated(
  { document: 'users/{uid}/transactions/{txId}', region: REGION },
  async (event) => {
    const t = event.data?.data();
    if (!t || t.type !== 'expense' || t.source === 'import' || t.source === 'recurring') return;
    const { uid, txId } = event.params;
    const ctx = await loadUserContext(uid);
    const now = new Date();
    const hits = await anomaliesFor(ctx, [{ id: txId, ...t }], now);
    if (!hits.length) return;
    const a = hits[0];
    const fmt = new Intl.NumberFormat('vi-VN').format;
    const title = `Unusual ${a.category} expense`;
    const body = `${a.merchant ?? a.category}: ${fmt(a.amountMinor)} — usually about ${fmt(a.typicalMinor)}.`;
    await userRef(uid).collection('insights').doc(`anomaly-${txId}`).set({
      kind: 'anomaly', title, body, data: { ...a }, createdAt: FieldValue.serverTimestamp(),
    });
    await notifyUser(uid, title, body, { route: `/transactions/${txId}` });
  },
);

/** Daily: posts due recurring transactions for rules with autoCreate (F-LED-7) and reminds for others. */
export const postRecurring = onSchedule(
  { schedule: 'every day 06:00', timeZone: TZ, region: REGION, timeoutSeconds: 300 },
  async () => {
    const now = Date.now();
    for (const uid of await allUserIds()) {
      const rules = await userRef(uid).collection('recurringRules').where('active', '==', true).get();
      for (const r of rules.docs) {
        try {
          await postDueRule(uid, r.ref, now);
        } catch (err) {
          console.error('postRecurring failed', { uid, rule: r.id, err });
        }
      }
    }
  },
);

async function postDueRule(uid: string, ref: FirebaseFirestore.DocumentReference, now: number) {
  await db.runTransaction(async (t) => {
    const snap = await t.get(ref);
    const r = snap.data();
    if (!r || !r.active) return;
    let next = (r.nextExpectedAt as Timestamp).toDate();
    let guard = 0;
    while (next.getTime() <= now && guard++ < 24) {
      if (r.autoCreate && r.accountId && r.amountMinor > 0) {
        t.set(userRef(uid).collection('transactions').doc(`rec-${ref.id}-${next.toISOString().slice(0, 10)}`), {
          type: r.type ?? 'expense',
          amountMinor: r.amountMinor,
          currency: r.currency ?? 'VND',
          amountBaseMinor: r.amountBaseMinor ?? r.amountMinor,
          accountId: r.accountId,
          categoryId: r.categoryId ?? null,
          merchant: r.merchant ?? null,
          merchantNormalized: r.merchantNormalized ?? null,
          note: null,
          tags: [],
          occurredAt: Timestamp.fromDate(next),
          source: 'recurring',
          recurringRuleId: ref.id,
          createdAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
      next = nextDate(next, r.cadence);
    }
    t.update(ref, { nextExpectedAt: Timestamp.fromDate(next) });
  });
}

/** Daily: reminds about debts due tomorrow, today or overdue (once per due date). */
export const debtReminders = onSchedule(
  { schedule: 'every day 08:00', timeZone: TZ, region: REGION, timeoutSeconds: 300 },
  async () => {
    const now = new Date();
    for (const uid of await allUserIds()) {
      try {
        await remindDebts(uid, now);
      } catch (err) {
        console.error('debtReminders failed', { uid, err });
      }
    }
  },
);

export async function remindDebts(uid: string, now = new Date()): Promise<number> {
  const [user, people] = await Promise.all([
    userRef(uid).get(),
    userRef(uid).collection('accounts').where('type', '==', 'person').get(),
  ]);
  const u = user.data() ?? {};
  const tz = (u.timezone as string) ?? TZ;
  const lang = String(u.locale ?? 'vi').startsWith('vi') ? 'vi' : 'en';
  let sent = 0;
  for (const doc of people.docs) {
    const a = doc.data();
    const r = debtReminder({
      name: a.name,
      currency: a.currency ?? 'VND',
      balanceMinor: (a.balanceMinor as number) ?? (a.openingBalanceMinor as number) ?? 0,
      dueAt: (a.dueAt as Timestamp | null | undefined)?.toDate() ?? null,
      archived: !!a.archived,
      remindedFor: a.remindedFor ?? null,
    }, now, tz, lang);
    if (!r) continue;
    await notifyUser(uid, r.title, r.body, { route: '/more/debts/' + doc.id });
    await doc.ref.update({ remindedFor: r.key });
    sent++;
  }
  return sent;
}
