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
