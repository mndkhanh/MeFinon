import { getMessaging } from 'firebase-admin/messaging';
import { FieldValue } from 'firebase-admin/firestore';
import { userRef } from './admin.js';

/** Sends a push to all of the user's registered devices; prunes dead tokens. Never throws. */
export async function notifyUser(uid: string, title: string, body: string, data: Record<string, string> = {}): Promise<void> {
  try {
    const user = await userRef(uid).get();
    const tokens = (user.data()?.fcmTokens as string[] | undefined) ?? [];
    if (!tokens.length) return;
    const res = await getMessaging().sendEachForMulticast({
      tokens,
      notification: { title, body },
      data,
      android: { priority: 'high' },
    });
    const dead = res.responses
      .map((r, i) => (!r.success && /registration-token-not-registered|invalid-registration-token|invalid-argument/.test(r.error?.code ?? '') ? tokens[i] : null))
      .filter((t): t is string => !!t);
    if (dead.length) await userRef(uid).update({ fcmTokens: FieldValue.arrayRemove(...dead) });
  } catch (err) {
    console.warn('notifyUser failed', { uid, err });
  }
}
