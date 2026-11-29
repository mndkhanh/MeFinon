# MeFinon — Product & Technical Specification

> Personal finance tracker with AI-assisted expense capture and financial insights.
> Status: v1.0 — implemented (see §13) · 2026-11-29

---

## 1. Summary

MeFinon is a personal (single-owner) mobile app for tracking income, expenses, and overall financial status. The main difference from a normal expense tracker is that **AI does the data entry**: you photograph a receipt or invoice, or type/speak a sentence like "cà phê 45k sáng nay", and the app pulls out structured transaction data, suggests a category, and saves it after you confirm it. AI also produces summaries, flags unusual spending, and answers questions about your money in plain language.

**Stack:** Flutter (iOS + Android, web optional later) · Firebase (Auth, Firestore, Storage, Cloud Functions, App Check, Remote Config, Crashlytics) · Gemini through Firebase (Genkit in Cloud Functions).

---

## 2. Business Requirements

### 2.1 Problem
- Logging expenses by hand is tedious, so people stop doing it within weeks.
- Paper and e-receipts pile up, and the details (merchant, items, tax) are lost.
- Raw transaction lists don't answer the real questions: *Where is my money going? Am I on track this month? Can I afford X?*

### 2.2 Goals
| # | Goal | Success metric |
|---|------|----------------|
| G1 | Make capturing an expense take almost no effort | Median time from receipt photo to saved transaction **< 10 s** |
| G2 | Accurate automatic extraction | **≥ 90%** of receipts have correct total, date, and merchant without manual edits |
| G3 | Keep the habit going | Transactions logged on **≥ 5 days/week** for 3 consecutive months |
| G4 | Clear view of financial status | Net worth, monthly cash flow, and budget status visible on the home screen in one glance |
| G5 | Useful insights | At least one useful insight per week (rated by thumbs up/down) |

### 2.3 Non-goals (v1)
- Multi-user / family sharing, or anything multi-tenant SaaS.
- Live bank syncing (Plaid, open banking) and SMS/email notification parsing. Data comes in only through **manual entry, receipts, screenshots, and CSV**.
- Investment trading, tax filing, financial advice with regulatory weight.
- Moving money or making payments of any kind. The app **only reads and records**.

### 2.4 User
**The owner.** One technical user who tracks personal finances across cash, bank accounts, e-wallets (e.g. MoMo, ZaloPay), and credit cards. Receipts may be in **Vietnamese or English**. Most spending is in one base currency, with occasional foreign currency.

### 2.5 Core User Stories
1. **Snap a receipt:** I take a photo or pick one from the gallery. The app extracts merchant, date, total, tax, line items, and payment method, suggests a category, and I confirm or edit before it saves.
2. **Quick add with natural language:** I type or say "grab 32k to office" and it becomes a transaction.
3. **Import a screenshot:** I share a banking-app or e-wallet screenshot to MeFinon and it extracts one or more transactions.
4. **Manual entry:** I can always add or edit a transaction by hand.
5. **Accounts & balances:** I keep several accounts (cash, bank, card, wallet) and see each balance plus my total net worth.
6. **Budgets:** I set monthly budgets per category and get a warning at 80% and at 100%.
7. **Dashboard:** I see this month's income, spending, and net, a category breakdown, and trends against previous months.
8. **Ask my finances:** I ask "How much did I spend on food in October vs September?" and get an answer with numbers and a chart.
9. **Insights:** I get a weekly digest covering unusual spending, subscriptions I might have forgotten, and progress toward goals.
10. **Recurring:** The app spots recurring payments (rent, subscriptions) and can pre-fill them.
11. **Search & filter:** I can search by merchant, category, amount range, date, account, or tag.
12. **Export:** I can export my data to CSV/JSON at any time. It's my data.

---

## 3. Functional Requirements

### 3.1 Capture
| ID | Requirement | Priority |
|----|-------------|----------|
| F-CAP-1 | Camera capture with auto-crop / edge detection; gallery picker; multi-page receipts | MVP |
| F-CAP-2 | AI extraction of: merchant, date/time, currency, subtotal, tax, tip, total, line items (name, qty, unit price), payment method, suggested category | MVP |
| F-CAP-3 | Review screen: extracted fields shown next to the image; low-confidence fields highlighted; one-tap save | MVP |
| F-CAP-4 | Original image stored and linked to the transaction | MVP |
| F-CAP-5 | Natural-language quick add (text) | MVP |
| F-CAP-6 | Screenshot import of bank/e-wallet history, producing multiple transactions with duplicate detection | v1.1 |
| F-CAP-7 | Voice quick add (speech-to-text, then the same NL pipeline) | v1.1 |
| F-CAP-8 | Share-sheet target ("Share to MeFinon") from other apps | v1.1 |
| F-CAP-9 | Offline capture: queue the image and extract when back online | v1.1 |
| F-CAP-10 | PDF invoice / e-receipt import | v1.2 |

### 3.2 Ledger
| ID | Requirement | Priority |
|----|-------------|----------|
| F-LED-1 | Transaction CRUD: type (expense / income / transfer), amount, currency, account, category, date, merchant, note, tags, attachments | MVP |
| F-LED-2 | Accounts CRUD with opening balance; balances computed from transactions | MVP |
| F-LED-3 | Transfers between accounts (not counted as income or expense) | MVP |
| F-LED-4 | Default category tree (editable), icons and colors | MVP |
| F-LED-5 | Split transaction across categories (e.g. a supermarket receipt split into groceries and household) | v1.1 |
| F-LED-6 | Multi-currency, with the exchange rate stored per transaction and reports converted to the base currency | v1.1 |
| F-LED-7 | Recurring transaction rules, either detected or created manually | v1.1 |
| F-LED-8 | Debts with people: who owes you and whom you owe, lend / borrow / partial repayments, optional due date with push reminders, settle up; quick add and chat understand them ("cho Nam mượn 500k", "who still owes me?") | v1.1 |

### 3.3 Planning & Status
| ID | Requirement | Priority |
|----|-------------|----------|
| F-PLN-1 | Monthly budget per category with alerts at 80% and 100% | MVP |
| F-PLN-2 | Dashboard: net worth, month cash flow, category donut, 6-month trend | MVP |
| F-PLN-3 | Savings goals (target amount and date, progress) | v1.1 |
| F-PLN-4 | Reports: by category, merchant, account, tag, and period; month-over-month comparison | v1.1 |

### 3.4 AI Insights
| ID | Requirement | Priority |
|----|-------------|----------|
| F-AI-1 | Auto-categorization that learns from my corrections (merchant-to-category memory) | MVP |
| F-AI-2 | "Ask MeFinon" chat over my data (answers based on computed aggregates, not guesses) | v1.1 |
| F-AI-3 | Weekly digest: spending summary, anomalies, budget risk, forecast for month end | v1.1 |
| F-AI-4 | Subscription and recurring-charge detection | v1.1 |
| F-AI-5 | Anomaly alerts (charge well above the usual for that merchant or category, possible duplicate) | v1.2 |
| F-AI-6 | What-if planning in chat ("if I save 3tr/month, when do I reach 50tr?", "can I afford a 15tr laptop in March?"), with projections computed in code | v1.1 |

### 3.5 Data Ownership
| ID | Requirement | Priority |
|----|-------------|----------|
| F-DAT-1 | Export everything (CSV + JSON + receipt images zip) | MVP |
| F-DAT-2 | CSV import (from other apps or a spreadsheet) | v1.1 |
| F-DAT-3 | Delete account and all data | MVP |

---

## 4. Technical Architecture

### 4.1 Overview

```
┌──────────────────────────── Flutter App ────────────────────────────┐
│  UI (Material 3)  ──  State (Riverpod)  ──  Repositories            │
│        │                                   │            │           │
│   Camera/Picker                     Firestore SDK   Storage SDK     │
│   (image compress)                  (offline cache)  (upload)       │
└────────┬───────────────────────────────┬───────────────┬────────────┘
         │ callable (App Check + Auth)    │               │
         ▼                                ▼               ▼
┌──────────────── Cloud Functions (2nd gen, TypeScript) ──────────────┐
│  extractReceipt   parseQuickAdd   askFinances   weeklyDigest (cron) │
│  onTransactionWrite (aggregates, budget alerts)                     │
│              │  Genkit  →  Gemini (vision + structured output)      │
└──────────────┴──────────────────────────────────────────────────────┘
         │                                │
     Firestore                     Cloud Storage
 (users/{uid}/...)              (users/{uid}/receipts/...)
```

### 4.2 Technology Choices

| Layer | Choice | Rationale |
|-------|--------|-----------|
| Client | **Flutter 3.x**, Dart 3, Material 3 | Required; one codebase for iOS and Android |
| State mgmt | **Riverpod** (with code generation) | Testable, compile-safe, works well with streams |
| Routing | **go_router** | Declarative, supports deep links and share intents |
| Models | **freezed** + **json_serializable** | Immutable models and Firestore (de)serialization |
| Charts | **fl_chart** | Mature, customizable |
| Camera / crop | `camera` / `image_picker` + `cunning_document_scanner` (or ML Kit document scanner) | Edge detection and a clean crop give better OCR accuracy |
| Local | Firestore offline persistence; `shared_preferences` for settings | No separate local DB needed in MVP |
| Auth | **Firebase Auth** — Google Sign-In (+ Apple on iOS) | Single owner; simple |
| Database | **Cloud Firestore** | Real-time, offline sync, security rules |
| Files | **Cloud Storage for Firebase** | Receipt images |
| Backend | **Cloud Functions 2nd gen (TypeScript, Node LTS)** | Keeps prompts and model keys on the server; runs aggregates and scheduled jobs |
| AI orchestration | **Genkit** (Firebase) | Typed flows, Zod schemas for structured output, tracing and evals |
| LLM | **Provider-pluggable through Genkit plugins.** Default is **Gemini** (Flash tier for extraction and parsing; Pro tier for chat and digest). Other providers (e.g. Claude via the Anthropic plugin) can be swapped in or compared per flow. Provider and model for each flow live in Remote Config | Gemini: multimodal, cheap, native to Firebase. Pluggable: you're never locked in, and providers can be A/B-tested on the eval set |
| Abuse protection | **Firebase App Check** (App Attest / Play Integrity) | Only the real app can call functions or AI |
| Config | **Remote Config** | Model names, prompt versions, feature flags |
| Observability | **Crashlytics**, **Performance Monitoring**, Genkit traces, Cloud Logging | |
| Notifications | **FCM** | Budget alerts, weekly digest |
| CI/CD | GitHub Actions: `flutter analyze`, `flutter test`, functions lint/test; Firebase App Distribution for test builds | |
| Environments | Two Firebase projects: `mefinon-dev`, `mefinon-prod` (flavors) | |

> **Why run AI in Cloud Functions instead of calling Firebase AI Logic from the client?** Extraction results get validated, normalized (currency, dates), and enriched with my category memory before they reach the client, and prompts can change without an app release. Firebase AI Logic (client SDK) is still an option for lightweight, low-risk features later.

### 4.3 Flutter Project Structure (feature-first)

```
lib/
  main_dev.dart / main_prod.dart
  app/            # router, theme, bootstrap, DI
  core/           # money/currency utils, date utils, errors, widgets
  features/
    auth/
    accounts/
    transactions/   # data/ domain/ presentation/
    capture/        # camera, review screen, quick-add
    categories/
    budgets/
    dashboard/
    insights/       # ask chat, digest
    settings/       # export, delete, preferences
functions/
  src/
    flows/          # extractReceipt, parseQuickAdd, askFinances, weeklyDigest
    triggers/       # onTransactionWrite, scheduled jobs
    schemas/        # Zod schemas shared by flows
    prompts/        # versioned .prompt files (dotprompt)
  test/
firestore.rules
storage.rules
firestore.indexes.json
```

---

## 5. Data Model (Firestore)

Everything sits under `users/{uid}` so security rules stay simple. **Money is stored as integer minor units** (`amountMinor`) with an ISO-4217 `currency`, and never as floats. (VND has 0 decimal places, USD has 2.)

```
users/{uid}
  displayName, baseCurrency ("VND"), locale ("vi-VN"), timezone, createdAt

users/{uid}/accounts/{accountId}
  name, type: cash|bank|credit_card|ewallet|savings|investment|person
  currency, openingBalanceMinor, archived, color, icon, createdAt
  dueAt?, remindedFor?        # person (debt) accounts only; remindedFor is written by the reminder job
  # A person account is a debt (F-LED-8): balance > 0 = they owe you, < 0 = you owe them.
  # Lending / paying back = transfer from your account to the person; borrowing / being repaid = the reverse.
  # Debts therefore count in net worth but never as income or spending.

users/{uid}/categories/{categoryId}
  name, kind: expense|income, parentId?, icon, color, archived, sortOrder

users/{uid}/transactions/{txId}
  type: expense|income|transfer
  amountMinor, currency, fxRateToBase?, amountBaseMinor
  accountId, toAccountId? (transfer)
  categoryId?, merchant?, merchantNormalized?
  occurredAt (timestamp), note?, tags[]
  lineItems[]? { name, qty, unitPriceMinor, totalMinor }
  taxMinor?, tipMinor?
  source: manual|receipt|quick_add|screenshot|import|recurring
  receiptId?, recurringRuleId?
  ai?: { model, promptVersion, confidence, correctedFields[] }
  createdAt, updatedAt

users/{uid}/receipts/{receiptId}
  storagePath, status: uploaded|processing|extracted|failed|confirmed
  extraction (raw structured JSON), error?, transactionIds[], createdAt

users/{uid}/budgets/{budgetId}
  categoryId, period: monthly, amountMinor, currency, alertThresholds [0.8, 1.0]

users/{uid}/merchantRules/{merchantNormalized}
  categoryId, hits, lastUsedAt          # learned from user corrections

users/{uid}/recurringRules/{ruleId}
  merchant, amountMinor, cadence, nextExpectedAt, categoryId, accountId, active

users/{uid}/monthlyStats/{yyyy-MM}     # maintained by onTransactionWrite
  incomeMinor, expenseMinor, byCategory{catId: minor}, byAccount{...}, txCount

users/{uid}/insights/{insightId}
  kind: digest|anomaly|subscription|budget, title, body, data, createdAt, rating?
```

**Indexes:** `transactions` on (`occurredAt desc`), (`categoryId`, `occurredAt desc`), (`accountId`, `occurredAt desc`), (`merchantNormalized`, `occurredAt desc`).

**Account balance** = `openingBalanceMinor` + sum of signed transactions. Cached on the account doc by the write trigger and recomputable on demand.

---

## 6. AI Pipelines

### 6.1 Receipt Extraction (`extractReceipt`)
1. Client compresses the image (long edge ≈ 1600 px, JPEG q≈80) and uploads it to `users/{uid}/receipts/{receiptId}.jpg`.
2. Client calls the `extractReceipt({receiptId})` callable, which requires Auth and App Check.
3. The function loads the image and calls Gemini (vision) through a Genkit flow with a **strict Zod output schema**:
   ```ts
   { merchant, merchantAddress?, occurredAt (ISO), currency (ISO-4217),
     subtotal?, tax?, tip?, total, paymentMethod?: cash|card|ewallet|bank|unknown,
     lineItems: [{ name, qty, unitPrice, total }],
     suggestedCategory, language, confidence: { overall, total, date, merchant } }
   ```
4. **Post-processing (deterministic, not AI):**
   - Convert amounts to minor units and parse Vietnamese number formats (`45.000`, `45k`, `1,2tr`).
   - Check `sum(lineItems) + tax + tip ≈ total`. On mismatch, lower confidence and flag the field.
   - Look up `merchantRules`; a learned category overrides the AI suggestion.
   - Duplicate check: same amount and merchant within ±1 day.
5. Save the result to `receipts/{id}.extraction` with status `extracted` and return it to the client.
6. Client shows the **review screen** with low-confidence fields highlighted. When I confirm, the transaction is written. Any field I edit goes into `ai.correctedFields`, and a category edit updates `merchantRules` (this is the feedback loop).

**Latency target:** p50 under 5 s and p95 under 10 s from upload to review screen.

### 6.2 Natural-language Quick Add (`parseQuickAdd`)
Text in, then a Flash model with structured output returns `{type, amount, currency, merchant?, category?, account?, occurredAt}`. Relative dates ("hôm qua", "last Friday") are resolved using the user's timezone. Vietnamese shorthand (`k` = thousand, `tr`/`m` = million) is handled. Same review and confirm flow as receipts.
Debts: the model also returns `debt: {action: lend|borrow|repaid_to_me|repay, person}`; code turns it into a transfer with the person account. People are matched by exact name (case- and accent-insensitive, never fuzzily); an unknown name comes back as `newPerson` and the app creates that person when the user saves.

### 6.3 Ask MeFinon (`askFinances`) — v1.1
- **The LLM never does arithmetic over raw data.** It uses **tool calling** with server-side tools:
  `getSpendingByCategory(period)`, `getTransactions(filter)`, `getMonthlyStats(range)`, `getBudgetStatus(month)`, `getNetWorth()`.
- Tools run Firestore queries scoped to the caller's `uid`. The model writes the explanation, and the numbers come from tool output.
- **What-if planning (F-AI-6):** extra deterministic tools `projectSavings(monthlyAmountMinor, targetMinor, startBalanceMinor?)`, `projectMonthEnd(month)` and `affordability(amountMinor, byDate)`. These use my real average income, spending and current balances. The model turns my question into tool calls and explains the result together with the assumptions it used.
- The response can include a chart spec (`{type: bar|line|donut, series}`), which the client renders with fl_chart.

### 6.4 Weekly Digest (`weeklyDigest`) — v1.1
A scheduled function (Monday 08:00 in the user's timezone) computes aggregates in code (week vs. 4-week average, budget burn rate, month-end forecast, new recurring charges, outliers above 2σ for each merchant or category). It sends those facts to the model to write a short summary, saves it to `insights`, and sends an FCM push.

### 6.5 AI Quality & Governance
- Prompts are versioned (dotprompt files) and every AI-created transaction records `model` and `promptVersion`.
- **Eval set:** 50+ real receipts (VN and EN, printed, thermal, handwritten, e-receipts) with ground truth. Run Genkit evals in CI when prompts change and block regressions on total/date/merchant accuracy.
- Provider, model IDs and prompt versions live in Remote Config, so they can change without a release. Flows only call a thin `llm` wrapper, never a provider SDK directly. The eval suite can run the same receipts against several providers to compare accuracy, latency and cost.
- Fallback: if the AI call fails or times out, the receipt stays `failed` and the review screen opens with empty fields for manual entry. Capture never gets blocked.

---

## 7. Security & Privacy

Financial data is sensitive, so even a single-user app gets proper security.

- **Firestore/Storage rules:** `request.auth.uid == uid` on every `users/{uid}/**` path, plus schema validation (types, `amountMinor` is an int, allowed enums). Clients **cannot write** `monthlyStats`, `insights`, or `receipts.extraction`; only functions can.
- **Owner allow-list (optional):** because this is a personal app, sign-in can be limited to the owner's UID through a blocking Auth function, so no one else can create an account.
- ~~App Check~~ **Out of scope** (owner decision, 2026-11-29): the app is sideloaded, not on the Play Store, so Play Integrity can't attest it. Cost is bounded by the AI key's spending cap and `maxInstances`.
- **No secrets in the client.** Model access is server-side only (service account / Secret Manager).
- **Data sent to AI:** only the receipt image or query text, plus the minimum aggregates needed. No account numbers. Every provider is used under terms where **prompts are not used for training** (e.g. Gemini via Vertex AI / paid tier, Anthropic API).
- **Device:** optional biometric/PIN lock on app open (`local_auth`), and receipt thumbnails hidden in the app switcher.
- **Retention:** receipt images are kept forever unless I delete them (Storage cost is negligible at personal scale).
- Full export and full deletion are available (F-DAT-1/3).

---

## 8. Non-functional Requirements

| Area | Requirement |
|------|-------------|
| Performance | Cold start < 2 s on a mid-range Android; dashboard renders from cache < 500 ms |
| Offline | View, search, and manual add/edit fully work offline (Firestore cache); AI capture queues for later |
| Reliability | No transaction is ever lost: writes are confirmed and receipt uploads resume |
| Accuracy | Money math uses integers only and passes property-based tests for currency formatting/parsing |
| Localization | Vietnamese and English UI (`intl`/ARB); locale-aware number, date, and currency formatting |
| Accessibility | Dynamic type, screen-reader labels, color-blind-safe chart palette |
| Cost | Target **< US$5/month** at personal usage (~300 receipts/month on a Flash-tier model, within the Firebase Blaze free allowances) |
| Testing | Unit tests (domain, parsing, money), widget tests (review screen, forms), Firestore rules tests (emulator), function tests with a mocked model, and the AI eval suite |
| Dev experience | Firebase Emulator Suite for local dev; flavors for dev/prod |

---

## 9. Key Screens

1. **Home / Dashboard:** net worth, month in/out/net, budget bars, category donut, recent transactions, and a big **capture FAB** (camera / quick add / manual).
2. **Capture → Review:** image on top, editable extracted fields below with confidence highlights, plus a line-item list.
3. **Transactions:** grouped by day, with search, filters, and swipe to edit or delete.
4. **Transaction detail:** fields, receipt image, line items, AI metadata.
5. **Accounts:** list with balances; account detail with history.
5a. **Debts** (More → Debts): owed-to-you / you-owe totals, people with overdue flags, per-person history with *I gave money*, *I got money* and *Settle up*.
6. **Budgets:** per-category progress for the month.
7. **Insights / Ask:** digest cards and chat.
8. **Settings:** base currency, categories, merchant rules, security lock, export, delete.

---

## 10. Delivery Plan

| Phase | Scope | Exit criteria |
|-------|-------|---------------|
| **M0 — Foundation** (1 wk) | Flutter app scaffold (flavors, Riverpod, go_router, theme, i18n), Firebase dev/prod projects for Android **and** iOS, Auth (Google + Apple Sign-In), App Check (Play Integrity + App Attest), rules, emulators, CI | Sign in and an empty dashboard on both an Android and an iOS device; rules tests green |
| **M1 — Ledger MVP** (2 wk) | Accounts, categories, manual transactions, transfers, balances, transaction list/search, export | I can replace my spreadsheet |
| **M2 — AI Capture** (2 wk) | Receipt upload, `extractReceipt`, review screen, merchant-rule learning, quick add, eval set v1 | ≥ 90% field accuracy on the eval set; < 10 s p95 |
| **M3 — Status & Budgets** (1–2 wk) | Monthly stats trigger, dashboard charts, budgets and FCM alerts | Dashboard correct against manual calculation |
| **M4 — Insights** (2–3 wk) | Ask MeFinon (tool calling) with what-if planning, weekly digest, recurring/subscription detection, screenshot + CSV import | Answers and projections match hand calculations on a test question set |
| **M5 — Polish** | Voice, share sheet, offline capture queue, splits, multi-currency, goals | — |

---

## 11. Decisions (resolved 2026-11-29)

| # | Topic | Decision | Impact on the spec |
|---|-------|----------|--------------------|
| D1 | Base currency | **VND**; foreign currency is rare | Multi-currency (F-LED-6) stays in v1.1 |
| D2 | Platforms | **Android + iOS** from the start | M0 includes Apple Sign-In and App Attest |
| D3 | Data sources | **Manual, receipts, screenshots, CSV**. No SMS/email parsing | Listed as a non-goal; screenshot + CSV import moved into M4 |
| D4 | Ask MeFinon | **Q&A + what-if planning** | Added F-AI-6 and projection tools (§6.3) |
| D5 | Receipt images | **Keep forever** | No auto-delete setting |
| D6 | LLM provider | **Pluggable through Genkit**, Gemini by default | Provider/model per flow in Remote Config; multi-provider evals |

---

## 12. Glossary
- **Minor units:** the smallest currency unit stored as an integer (VND: 1 đồng; USD: 1 cent).
- **Merchant rule:** a learned mapping from a normalized merchant name to a category, built from my corrections.
- **Structured output:** an LLM response forced to match a JSON schema and then validated server-side.

---

## 13. Implementation Notes (2026-11-29)

All phases M0–M5 are implemented. These are the places where the build differs from the plan above, and why:

| Spec said | Built as | Reason |
|-----------|----------|--------|
| Riverpod with code generation, freezed models | Plain Riverpod 2 providers, hand-written immutable models with `fromDoc`/`toMap` | No build_runner step; full control over Firestore `Timestamp` and minor-unit conversions |
| Two Firebase projects (dev/prod), flavors | `--dart-define=ENV=dev\|prod`; **dev = local Emulator Suite** (`demo-mefinon`), prod = one real project | No cloud cost or setup for development; iOS flavors would also need Xcode schemes |
| ARB / `intl` code generation | `lib/l10n/strings*.dart`: an abstract `S` with `SVi`/`SEn` implementations | A missing translation is a compile error |
| dotprompt files | Versioned prompt builders in `functions/src/prompts/index.ts` (`PROMPT_VERSION`) | Typed parameters; the eval imports the exact production prompt |
| Google/Apple sign-in packages | `FirebaseAuth.signInWithProvider` (Google on Android + iOS, Apple on iOS) | Fewer native dependencies |
| Split transaction (F-LED-5) | N linked transactions sharing a `splitGroupId` | Stats, budgets and reports need no special cases |
| Multi-page receipts | `receipts.storagePath` + `extraPaths[]`; every page is sent to the model | |
| Account balance on demand | Cached `balanceMinor` maintained by triggers (idempotent per event id), plus `recomputeStats` rebuild in Settings | Exact balances offline; self-healing |
| FCM `register()` / FID | `getToken()` registration tokens | The Admin SDK multicast API targets registration tokens |
| Gemini by default | **OpenAI** by default (`DEFAULT_PROVIDERS` in `functions/src/genkit.ts`); Gemini and Claude still pluggable | Owner's choice; only the listed providers' keys are required |
| App Check (Play Integrity + App Attest) | **Removed** | Owner's choice; Play Integrity needs Play Store distribution |
| Owner allow-list via a blocking Auth function | **Open sign-up**; optional `OWNER_EMAILS` limits callables | Owner's choice; avoids requiring Identity Platform. Data stays per-user via security rules |
| Debts (F-LED-8) as a separate collection | A `person` **account type**; lending and repaying are transfers; daily `debtReminders` job (08:00) | Balances, history, net worth, offline and export reuse the ledger; no new aggregates |

**Verification:** `flutter analyze` is clean. The tests are 72 Flutter tests (unit, repository, and widget smoke tests of every screen in both languages), 30 function unit tests, 7 security-rules tests and 15 end-to-end emulator tests. The end-to-end tests use a deterministic fake model and cover triggers, balances, budget alerts, rebuild and every callable. The Android debug APK builds.

**Still manual:** provisioning the production Firebase project, store signing, the iOS build and Share Extension target (needs macOS/Xcode), and adding real labelled receipts to `functions/eval/receipts/` to measure G2 (≥ 90% accuracy). See README → Production setup.
