import { test } from 'node:test';
import assert from 'node:assert/strict';
import { debtReminder, formatMoney, localDateKey } from '../lib/debts.js';

const TZ = 'Asia/Ho_Chi_Minh';
const now = new Date('2026-11-29T01:00:00Z'); // 08:00 local
const at = (local: string) => new Date(`${local}T12:00:00+07:00`);
const debt = (over = {}) => ({ name: 'Nam', currency: 'VND', balanceMinor: 500000, dueAt: at('2026-11-30'), archived: false, remindedFor: null, ...over });

test('local date key uses the user timezone', () => {
  assert.equal(localDateKey(new Date('2026-11-29T18:00:00Z'), TZ), '2026-11-30');
});

test('formats money', () => {
  assert.equal(formatMoney(-1250000, 'VND'), '1.250.000 ₫');
  assert.equal(formatMoney(1250, 'USD'), '12.50 USD');
});

test('reminds a day before, on the day and when overdue', () => {
  assert.equal(debtReminder(debt(), now, TZ, 'en')?.body, 'Due tomorrow.');
  assert.equal(debtReminder(debt({ dueAt: at('2026-11-29') }), now, TZ, 'en')?.body, 'Due today.');
  assert.match(debtReminder(debt({ dueAt: at('2026-11-20') }), now, TZ, 'en')!.body, /Overdue since 2026-11-20/);
});

test('direction and language of the message', () => {
  assert.equal(debtReminder(debt(), now, TZ, 'en')?.title, 'Nam owes you 500.000 ₫');
  assert.equal(debtReminder(debt({ balanceMinor: -200000 }), now, TZ, 'vi')?.title, 'Bạn nợ Nam 200.000 ₫');
});

test('no reminder when far off, settled, archived, without due date or already sent', () => {
  assert.equal(debtReminder(debt({ dueAt: at('2026-12-05') }), now, TZ, 'en'), null);
  assert.equal(debtReminder(debt({ balanceMinor: 0 }), now, TZ, 'en'), null);
  assert.equal(debtReminder(debt({ archived: true }), now, TZ, 'en'), null);
  assert.equal(debtReminder(debt({ dueAt: null }), now, TZ, 'en'), null);
  assert.equal(debtReminder(debt({ remindedFor: '2026-11-30' }), now, TZ, 'en'), null);
  // A new due date re-arms the reminder.
  assert.ok(debtReminder(debt({ remindedFor: '2026-11-15' }), now, TZ, 'en'));
});
