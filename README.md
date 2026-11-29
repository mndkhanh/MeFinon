# MeFinon

Personal finance tracker for Android and iOS. AI does the data entry: snap a receipt, share a
banking screenshot, or type/say *"cà phê 45k sáng nay"*, review the extracted draft and save.
Built with **Flutter + Firebase**; AI runs server-side through **Genkit** (OpenAI by default,
Gemini or Claude can be switched in per deployment).

Product and technical spec: [`docs/SPEC.md`](docs/SPEC.md).

## Features

| Area | What you get |
|------|--------------|
| Capture | Document-scanner receipts (multi-page), photo / gallery, banking screenshots (several transactions at once), quick add by text or voice, "Share to MeFinon", offline capture queue, manual entry |
| AI review | Extracted merchant, date, total, VAT, tip, line items, payment method and category shown next to the image; unsure fields highlighted; duplicate warning; corrections recorded |
| Learning | Merchant → category rules learned from your choices override the AI |
| Ledger | Expenses, income, transfers, multi-currency with FX rate, splits across categories, tags, notes, search and filters |
| Status | Net worth, account balances, monthly cash flow, category donut, 6-month trend |
| Planning | Monthly budgets with 80% / 100% push alerts, savings goals, recurring rules with auto-posting |
| Debts | Who owes you and whom you owe: lend, borrow, partial repayments, settle up, due dates with push reminders; quick add understands *"cho Nam mượn 500k"*, chat answers *"who still owes me?"* |
| Insights | Weekly AI digest (Monday 08:00), unusual-expense alerts, subscription detection |
| Ask MeFinon | Chat Q&A and what-if planning ("save 3tr/month → when do I hit 50tr?", "can I afford 15tr by March?"). Numbers come from deterministic server tools, never from the model |
| Reports | By category / merchant / account / tag for 1–12 months, vs previous period |
| Your data | Export zip (CSV + JSON + receipt images), CSV import (bank statements, other apps), delete everything |
| Privacy | Per-user security rules, optional biometric lock, hide-amounts mode |
| Languages | Tiếng Việt and English |

## Repository layout

```
lib/
  app/          bootstrap, env, router, providers, shell (nav, app lock, push, share intake)
  core/         money (integer minor units + VN shorthand parser), dates, text normalization
  data/         Firestore models, repository, AI service (callables + uploads)
  features/     auth, onboarding, dashboard, transactions, capture, accounts, categories,
                plan (budgets & goals), insights (digest + Ask), reports, settings (import/export/rules)
  l10n/         strings (vi, en) — a missing translation is a compile error
  ui/           shared widgets and icons
functions/      Cloud Functions (TypeScript, 2nd gen) + Genkit flows
  src/flows/    extract (receipt/screenshot), quickAdd, ask (tool calling)
  src/triggers/ balances & monthly stats, budget alerts, digest, anomalies, recurring, debt reminders, auth
  src/lib/      deterministic money/time/normalization/projection logic (unit-tested)
  src/eval/     receipt-extraction accuracy eval (see functions/eval/README.md)
firestore.rules, storage.rules, firestore.indexes.json, remoteconfig.template.json
```

## Run locally (no cloud resources needed)

Prerequisites: Flutter (stable), Node 22+, Java 21+, Firebase CLI (`npm i -g firebase-tools`).

```bash
# 1. Backend
cd functions
npm install
cp .secret.local.example .secret.local   # put a real OPENAI_API_KEY here to use real AI
npm run build
cd ..
firebase emulators:start --project demo-mefinon      # UI: http://localhost:4000

# 2. App (another terminal), Android emulator or iOS simulator
flutter pub get
flutter run --dart-define=ENV=dev
# Physical device on the same Wi-Fi:
flutter run --dart-define=ENV=dev --dart-define=EMULATOR_HOST=192.168.1.10
```

Use **Dev sign-in (emulator)** on the sign-in screen. `demo-*` projects never touch real Firebase.

No AI key yet? Create `functions/.env.local` with the fake model used by the e2e tests:

```
MEFINON_FAKE_AI=1
AI_MODEL_EXTRACT=mefinon/fake
AI_MODEL_QUICK_ADD=mefinon/fake
AI_MODEL_CHAT=mefinon/fake
AI_MODEL_DIGEST=mefinon/fake
```

## Tests

```bash
flutter analyze && flutter test            # unit, repository and widget smoke tests (vi + en)
cd functions
npm test                                   # money, time, normalization, stats, projections
npm run test:rules:emulated                # Firestore & Storage security rules
npm run test:e2e                           # full emulator suite: triggers, balances, budgets, every callable
OPENAI_API_KEY=... npm run eval   # AI accuracy on your receipts
```

CI runs all of these except `eval` (`.github/workflows/ci.yml`).

> Windows note: `firebase emulators:exec` can leave the Firestore emulator `java.exe` running after
> the tests finish. If the next run says "port taken", stop that process.

## Production setup

1. **Firebase project** on the Blaze plan. Create Firestore and Storage in **`asia-southeast1`**
   (the functions and Firestore triggers run there).
2. **Authentication**: enable Google, and Apple for iOS. The app is open to anyone who signs in;
   each user only sees their own data (security rules).
3. **Configure the app**:
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure --project=<project-id> --platforms=android,ios --out=lib/app/firebase_options_prod.dart
   firebase use --add            # alias it, e.g. "prod"
   ```
   This writes `android/app/google-services.json` and `ios/Runner/GoogleService-Info.plist`
   (git-ignored). The Android Gradle build enables the google-services and Crashlytics plugins
   only when that file exists.
4. **Secrets and owner allow-list**:
   ```bash
   # Optional: limit the AI and backend calls to some emails (empty = anyone signed in).
   echo "OWNER_EMAILS=" > functions/.env.<project-id>
   # AI provider: DEFAULT_PROVIDERS in functions/src/genkit.ts (default "openai"; also googleai,
   # anthropic, comma-separated, first = default). Set only the keys of the providers listed:
   firebase functions:secrets:set OPENAI_API_KEY      # googleai: GEMINI_API_KEY, anthropic: ANTHROPIC_API_KEY
   # (in a non-interactive shell add --data-file <file-with-the-key>)
   ```
5. **Deploy**:
   ```bash
   firebase deploy --only firestore,storage,functions,remoteconfig
   gcloud firestore fields ttls update expireAt --collection-group=_events --enable-ttl --project=<project-id>
   ```
6. **Spending cap**: set a monthly hard limit for your AI key (OpenAI: Settings → Limits). The app
   has no App Check (out of scope), so the cap and `maxInstances` are the cost guard.
7. **Android**: add SHA-1 and SHA-256 fingerprints (debug and release) to the Firebase app for
   Google sign-in, and set a release `signingConfig` in `android/app/build.gradle.kts`.
8. **iOS** (on macOS): set `platform :ios, '15.0'` in `ios/Podfile`, run `pod install`, and enable
   *Sign in with Apple*, *Push Notifications* and *Background Modes → Remote notifications*. Upload
   an APNs key to Firebase and add the URL scheme FlutterFire prints for Google sign-in. For
   "Share to MeFinon" on iOS, add the Share Extension target as described in the
   [`receive_sharing_intent` README](https://pub.dev/packages/receive_sharing_intent). Android
   works out of the box.
9. **Build**:
   ```bash
   flutter build appbundle --dart-define=ENV=prod
   flutter build ipa --dart-define=ENV=prod
   ```

## Switching or comparing AI providers

Every AI feature reads its model from Remote Config (`ai_model_extract`, `ai_model_quick_add`,
`ai_model_chat`, `ai_model_digest`), for example `googleai/gemini-2.5-flash` or
`anthropic/claude-sonnet-5-5`. Changes apply within 5 minutes and need no redeploy or app update.
Run `npm run eval` with several models first to compare accuracy and latency on your receipts.

## Cost

At personal scale (about 300 receipts per month on a Flash-class model) this stays within the
Firebase free allowances plus a few US dollars of model usage per month. Receipt images are kept
until you delete them.
