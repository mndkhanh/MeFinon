import { db, userRef } from './admin.js';

export interface CategoryInfo { id: string; name: string; kind: 'expense' | 'income'; parentId?: string | null }
export interface AccountInfo { id: string; name: string; type: string; currency: string; archived: boolean }

export interface UserContext {
  uid: string;
  baseCurrency: string;
  timezone: string;
  locale: string;
  categories: CategoryInfo[];
  accounts: AccountInfo[];
}

export async function loadUserContext(uid: string): Promise<UserContext> {
  const [user, cats, accts] = await Promise.all([
    userRef(uid).get(),
    userRef(uid).collection('categories').where('archived', '==', false).get(),
    userRef(uid).collection('accounts').where('archived', '==', false).get(),
  ]);
  const u = user.data() ?? {};
  return {
    uid,
    baseCurrency: u.baseCurrency ?? 'VND',
    timezone: u.timezone ?? 'Asia/Ho_Chi_Minh',
    locale: u.locale ?? 'vi-VN',
    categories: cats.docs.map((d) => ({ id: d.id, name: d.data().name, kind: d.data().kind, parentId: d.data().parentId ?? null })),
    accounts: accts.docs.map((d) => ({
      id: d.id, name: d.data().name, type: d.data().type, currency: d.data().currency, archived: false,
    })),
  };
}

export async function merchantRuleCategory(uid: string, merchantNormalized: string | null): Promise<string | null> {
  if (!merchantNormalized) return null;
  const doc = await userRef(uid).collection('merchantRules').doc(merchantNormalized).get();
  return (doc.exists && (doc.data()?.categoryId as string)) || null;
}

/** Finds an existing transaction with the same amount (and merchant, if known) within ±1 day. */
export async function findDuplicate(
  uid: string,
  amountMinor: number,
  occurredAt: Date,
  merchantNormalized: string | null,
): Promise<string | null> {
  const day = 24 * 3600 * 1000;
  const snap = await userRef(uid)
    .collection('transactions')
    .where('occurredAt', '>=', new Date(occurredAt.getTime() - day))
    .where('occurredAt', '<=', new Date(occurredAt.getTime() + day))
    .get();
  const hit = snap.docs.find((d) => {
    const t = d.data();
    if (t.amountMinor !== amountMinor) return false;
    return !merchantNormalized || !t.merchantNormalized || t.merchantNormalized === merchantNormalized;
  });
  return hit?.id ?? null;
}

export function categoryIdByName(ctx: UserContext, name: string | null, kind: 'expense' | 'income'): string | null {
  if (!name) return null;
  const n = name.trim().toLowerCase();
  const match = ctx.categories.find((c) => c.kind === kind && c.name.toLowerCase() === n)
    ?? ctx.categories.find((c) => c.name.toLowerCase() === n);
  return match?.id ?? null;
}

/** The user's own money accounts (not debts with people). */
export function ownAccounts(ctx: UserContext): AccountInfo[] {
  return ctx.accounts.filter((a) => a.type !== 'person');
}

/** Lowercase, accents removed ("Đức" -> "duc"), for matching names. */
export function foldName(s: string): string {
  return s.normalize('NFD').replace(/\p{M}/gu, '').replace(/[đĐ]/g, 'd').toLowerCase().trim();
}

/** Matches a hint against the user's own accounts (fuzzy) or a person (exact name only). */
export function accountIdByHint(ctx: UserContext, hint: string | null): string | null {
  if (!hint) return null;
  const h = hint.trim().toLowerCase();
  const own = ownAccounts(ctx);
  const match = own.find((a) => a.name.toLowerCase() === h)
    ?? own.find((a) => a.name.toLowerCase().includes(h) || h.includes(a.name.toLowerCase()))
    ?? own.find((a) => a.type === h || (h === 'cash' && a.type === 'cash') || (h.includes('momo') && a.type === 'ewallet'));
  return match?.id ?? personIdByName(ctx, hint);
}

/** A tracked person whose name matches exactly, ignoring case and accents. */
export function personIdByName(ctx: UserContext, name: string | null): string | null {
  if (!name?.trim()) return null;
  const n = foldName(name);
  return ctx.accounts.find((a) => a.type === 'person' && foldName(a.name) === n)?.id ?? null;
}

/** Default account for money the user spends: cash, else the first own account. */
export function defaultOwnAccountId(ctx: UserContext): string | null {
  const own = ownAccounts(ctx);
  return own.find((a) => a.type === 'cash')?.id ?? own[0]?.id ?? null;
}

export { db };
