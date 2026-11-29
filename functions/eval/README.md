# Receipt extraction eval

Measures how accurately the production prompt + normalization reads **your** receipts, and lets
you compare providers before switching `ai_model_extract` in Remote Config (spec §6.5).

## Dataset

Put pairs of files in `eval/receipts/` (this folder is git-ignored: receipts are personal data):

```
eval/receipts/highlands-2026-11-29.jpg
eval/receipts/highlands-2026-11-29.json
```

```json
{ "merchant": "Highlands Coffee", "date": "2026-11-29", "total": 99000, "currency": "VND" }
```

Aim for 50+ receipts: Vietnamese and English, printed, thermal (faded), handwritten, e-receipts,
long supermarket receipts, and screenshots of e-invoices.

## Run

```bash
cd functions
AI_PROVIDERS=openai OPENAI_API_KEY=sk-... npm run eval            # default model of the provider
AI_PROVIDERS=openai,googleai OPENAI_API_KEY=sk-... GEMINI_API_KEY=... npm run eval -- \
  openai/gpt-5.4-mini openai/gpt-5.5 googleai/gemini-2.5-flash
```

Each model gets total / date / merchant accuracy, average latency and the failing receipts.
The command exits non-zero if any score is below `EVAL_THRESHOLD` (default `0.9`), so you can use it
as a gate whenever you change `src/prompts/index.ts` (bump `PROMPT_VERSION` too).
