import { getRemoteConfig } from 'firebase-admin/remote-config';
import './lib/admin.js';

/**
 * AI configuration, sourced from Remote Config (server template) so the provider,
 * model and prompt version can change without an app release or redeploy.
 * Env vars override Remote Config (handy in the emulator), defaults apply last.
 */
export interface AiConfig {
  modelExtract: string;
  modelQuickAdd: string;
  modelChat: string;
  modelDigest: string;
  promptVersion: string;
}

const DEFAULTS: AiConfig = {
  modelExtract: 'googleai/gemini-2.5-flash',
  modelQuickAdd: 'googleai/gemini-2.5-flash',
  modelChat: 'googleai/gemini-2.5-pro',
  modelDigest: 'googleai/gemini-2.5-flash',
  promptVersion: 'v1',
};

const KEYS: Record<keyof AiConfig, string> = {
  modelExtract: 'ai_model_extract',
  modelQuickAdd: 'ai_model_quick_add',
  modelChat: 'ai_model_chat',
  modelDigest: 'ai_model_digest',
  promptVersion: 'ai_prompt_version',
};

let cached: { value: AiConfig; at: number } | null = null;
const TTL_MS = 5 * 60 * 1000;

export async function getAiConfig(): Promise<AiConfig> {
  if (cached && Date.now() - cached.at < TTL_MS) return cached.value;
  const value: AiConfig = { ...DEFAULTS };
  try {
    if (!process.env.FUNCTIONS_EMULATOR) {
      const template = await getRemoteConfig().getServerTemplate({
        defaultConfig: Object.fromEntries(
          Object.entries(KEYS).map(([k, rc]) => [rc, DEFAULTS[k as keyof AiConfig]]),
        ),
      });
      const config = template.evaluate();
      for (const [k, rc] of Object.entries(KEYS)) {
        const v = config.getString(rc);
        if (v) value[k as keyof AiConfig] = v;
      }
    }
  } catch (err) {
    console.warn('Remote Config unavailable, using defaults', err);
  }
  for (const [k, rc] of Object.entries(KEYS)) {
    const env = process.env[rc.toUpperCase()];
    if (env) value[k as keyof AiConfig] = env;
  }
  cached = { value, at: Date.now() };
  return value;
}
