import { genkit } from 'genkit';
import { googleAI } from '@genkit-ai/google-genai';
import { anthropic } from '@genkit-ai/anthropic';
import { defineSecret } from 'firebase-functions/params';

/**
 * Model provider keys. GEMINI_API_KEY is required. ANTHROPIC_API_KEY is optional:
 * set it (firebase functions:secrets:set ANTHROPIC_API_KEY) to enable `anthropic/...`
 * model ids in Remote Config. Use any placeholder value if you don't use Claude.
 */
export const geminiApiKey = defineSecret('GEMINI_API_KEY');
export const anthropicApiKey = defineSecret('ANTHROPIC_API_KEY');
export const aiSecrets = [geminiApiKey, anthropicApiKey];

type Plugin = NonNullable<Parameters<typeof genkit>[0]['plugins']>[number];

function plugins(): Plugin[] {
  const list: Plugin[] = [];
  const gemini = process.env.GEMINI_API_KEY;
  const claude = process.env.ANTHROPIC_API_KEY;
  // Always register googleAI so model refs resolve during deploy analysis; the key is read lazily.
  list.push(googleAI(gemini ? { apiKey: gemini } : undefined));
  if (claude && claude.startsWith('sk-')) {
    list.push(anthropic({ apiKey: claude }));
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
    } else if (text.includes('short note')) {
      out = {
        type: 'expense', amountText: '45k', currency: null, merchant: 'Grab', note: null, suggestedCategory: 'Transport',
        accountHint: 'cash', toAccountHint: null, occurredAt: null, confidence: 0.9,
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
