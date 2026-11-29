import { genkit } from 'genkit';
import { googleAI } from '@genkit-ai/google-genai';
import { anthropic } from '@genkit-ai/anthropic';
import { openAI } from '@genkit-ai/compat-oai/openai';
import { defineSecret } from 'firebase-functions/params';

/**
 * Model providers. DEFAULT_PROVIDERS is what production deploys with: only those providers' API
 * keys are required as secrets, and the first one supplies the default model for every AI task
 * (see config.ts). Remote Config can point a task at any listed provider.
 *
 * Change providers by editing DEFAULT_PROVIDERS (not functions/.env.<project>: the deploy CLI
 * decides which secrets to mount before it loads that file). The AI_PROVIDERS env var overrides
 * it only for local runs such as the eval script.
 */
export type Provider = 'googleai' | 'openai' | 'anthropic';

const SECRET_NAMES: Record<Provider, string> = {
  googleai: 'GEMINI_API_KEY',
  openai: 'OPENAI_API_KEY',
  anthropic: 'ANTHROPIC_API_KEY',
};

export const DEFAULT_PROVIDERS = 'openai';

export function parseProviders(raw: string | undefined): Provider[] {
  const list = (raw || DEFAULT_PROVIDERS)
    .split(',')
    .map((s) => s.trim().toLowerCase())
    .filter((s): s is Provider => s in SECRET_NAMES);
  return list.length ? [...new Set(list)] : parseProviders(DEFAULT_PROVIDERS);
}

export const providers = parseProviders(process.env.AI_PROVIDERS);
export const aiSecrets = providers.map((p) => defineSecret(SECRET_NAMES[p]));

type Plugin = NonNullable<Parameters<typeof genkit>[0]['plugins']>[number];

function plugins(): Plugin[] {
  const list: Plugin[] = [];
  for (const p of providers) {
    const key = process.env[SECRET_NAMES[p]];
    // Plugins are registered even without a key (deploy analysis); the key is used at call time.
    if (p === 'googleai') list.push(googleAI(key ? { apiKey: key } : undefined));
    if (p === 'openai') list.push(openAI({ apiKey: key || 'missing' }));
    if (p === 'anthropic' && key) list.push(anthropic({ apiKey: key }));
  }
  return list;
}

export const ai = genkit({ plugins: plugins() });

/**
 * Emulator-only deterministic model for end-to-end tests (MEFINON_FAKE_AI=1 in the emulator).
 * It answers with canned structured output chosen by the prompt, so the whole pipeline
 * (Storage -> model -> normalization -> Firestore) runs without an API key.
 */
if (process.env.FUNCTIONS_EMULATOR && process.env.MEFINON_FAKE_AI === '1') {
  ai.defineModel({ name: 'mefinon/fake', supports: { media: true, multiturn: true, tools: true, systemRole: true, output: ['json', 'text'] } }, async (req) => {
    const text = req.messages.flatMap((m) => m.content.map((p) => p.text ?? '')).join('\n');
    let out: unknown;
    if (text.includes('photo of a receipt')) {
      out = {
        isReceipt: true, merchant: 'Highlands Coffee', merchantAddress: null, occurredAt: '2026-11-29T08:15:00',
        currency: 'VND', subtotal: 90000, tax: 9000, tip: null, total: 99000, paymentMethod: 'cash',
        lineItems: [{ name: 'Phin sữa đá', qty: 2, unitPrice: 45000, total: 90000 }],
        suggestedCategory: 'Food & Drinks', language: 'vi',
        confidence: { overall: 0.95, total: 0.97, date: 0.9, merchant: 0.95 },
      };
    } else if (text.includes('screenshot of a banking')) {
      out = {
        source: 'MoMo',
        transactions: [
          { type: 'expense', amount: 1250000, currency: 'VND', counterparty: 'EVN', description: 'Tiền điện', occurredAt: '2026-11-28T20:00:00', suggestedCategory: 'Bills & Utilities', confidence: 0.9 },
          { type: 'income', amount: 500000, currency: 'VND', counterparty: 'Nguyen Van A', description: null, occurredAt: '2026-11-27T10:00:00', suggestedCategory: null, confidence: 0.8 },
        ],
      };
    } else if (text.includes('short note') && /mượn|trả/.test(text.split('\n').pop() ?? '')) {
      // "cho Nam mượn 500k" / "Nam trả 200k": debt with a person.
      const note = text.split('\n').pop() ?? '';
      const lend = note.includes('mượn');
      out = {
        type: 'transfer', amountText: lend ? '500k' : '200k', currency: null, merchant: null, note: null, suggestedCategory: null,
        accountHint: null, toAccountHint: null, occurredAt: null, confidence: 0.9,
        debt: { action: lend ? 'lend' : 'repaid_to_me', person: 'Nam' },
      };
    } else if (text.includes('short note')) {
      out = {
        type: 'expense', amountText: '45k', currency: null, merchant: 'Grab', note: null, suggestedCategory: 'Transport',
        accountHint: 'cash', toAccountHint: null, occurredAt: null, debt: null, confidence: 0.9,
      };
    } else if (req.tools?.some((t) => t.name === 'getBalances')) {
      // Chat: first turn calls a tool, second turn answers from the tool's output. This proves the
      // user context reaches uid-scoped tools.
      const toolResponse = req.messages.flatMap((m) => m.content).find((p) => p.toolResponse)?.toolResponse;
      if (!toolResponse) {
        return { message: { role: 'model', content: [{ toolRequest: { name: 'getBalances', input: {}, ref: '1' } }] }, finishReason: 'stop' };
      }
      const netWorth = (toolResponse.output as { netWorthMinor?: number })?.netWorthMinor;
      return { message: { role: 'model', content: [{ text: `Fake answer: your net worth is ${netWorth}.` }] }, finishReason: 'stop' };
    } else {
      return { message: { role: 'model', content: [{ text: 'Fake answer: you spent 99.000 ₫.' }] }, finishReason: 'stop' };
    }
    return { message: { role: 'model', content: [{ text: JSON.stringify(out) }] }, finishReason: 'stop' };
  });
}
