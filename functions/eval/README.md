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
GEMINI_API_KEY=... npm run eval                                   # default model
GEMINI_API_KEY=... ANTHROPIC_API_KEY=sk-... npm run eval -- \
  googleai/gemini-2.5-flash googleai/gemini-2.5-pro anthropic/claude-sonnet-5-5
```

Each model gets total / date / merchant accuracy, average latency and the failing receipts.
The command exits non-zero if any score is below `EVAL_THRESHOLD` (default `0.9`), so you can use it
as a gate whenever you change `src/prompts/index.ts` (bump `PROMPT_VERSION` too).
