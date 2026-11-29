import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parseProviders } from '../genkit.js';
import { PROVIDER_DEFAULTS } from '../config.js';

test('parseProviders keeps order, dedupes and ignores unknown names', () => {
  assert.deepEqual(parseProviders(undefined), ['googleai']);
  assert.deepEqual(parseProviders(''), ['googleai']);
  assert.deepEqual(parseProviders('openai'), ['openai']);
  assert.deepEqual(parseProviders(' OpenAI , googleai,openai,bogus'), ['openai', 'googleai']);
  assert.deepEqual(parseProviders('bogus'), ['googleai']);
});

test('every provider default model uses its own provider prefix', () => {
  for (const [provider, models] of Object.entries(PROVIDER_DEFAULTS)) {
    for (const m of Object.values(models)) assert.ok(m.startsWith(`${provider}/`), `${provider}: ${m}`);
  }
});
