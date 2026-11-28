import { HttpsError, type CallableOptions, type CallableRequest } from 'firebase-functions/v2/https';
import { defineString } from 'firebase-functions/params';

export const REGION = 'asia-southeast1';

/** App Check is enforced in production; the emulator has no attestation. */
const enforceAppCheck = !process.env.FUNCTIONS_EMULATOR;

export const callableOptions: CallableOptions = {
  region: REGION,
  enforceAppCheck,
  maxInstances: 5,
};

/** Comma-separated emails allowed to use the app (personal app: just the owner). Empty = anyone signed in. */
export const ownerEmails = defineString('OWNER_EMAILS', { default: '' });

export function allowedEmail(email: string | undefined | null): boolean {
  const list = ownerEmails.value().split(',').map((s) => s.trim().toLowerCase()).filter(Boolean);
  if (!list.length) return true;
  return !!email && list.includes(email.toLowerCase());
}

export function requireUid(req: CallableRequest): string {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in first');
  if (!allowedEmail(req.auth?.token.email as string | undefined)) {
    throw new HttpsError('permission-denied', 'This MeFinon instance is private');
  }
  return uid;
}
