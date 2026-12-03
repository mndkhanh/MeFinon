/**
 * MeFinon Cloud Functions entry point.
 * AI: extractReceipt, parseQuickAdd, askFinances, generateDigestNow, weeklyDigest
 * Ledger: onTransactionWrite, onAccountWrite, onTransactionCreated, postRecurring, recomputeStats
 * Account: deleteMyData. The app is open to anyone; OWNER_EMAILS (optional) limits the callables.
 */
export { extractReceipt } from './flows/extract.js';
export { parseQuickAdd } from './flows/quickAdd.js';
export { askFinances } from './flows/ask.js';
export { onTransactionWrite, recomputeStats } from './triggers/onTransactionWrite.js';
export { onAccountWrite } from './triggers/onAccountWrite.js';
export { weeklyDigest, generateDigestNow, onTransactionCreated, postRecurring, debtReminders } from './triggers/scheduled.js';
export { deleteMyData } from './triggers/auth.js';
