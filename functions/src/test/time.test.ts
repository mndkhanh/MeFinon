import { test } from 'node:test';
import assert from 'node:assert/strict';
import { addMonths, localToInstant, monthKey, monthRange, tzOffsetMinutes } from '../lib/time.js';

const VN = 'Asia/Ho_Chi_Minh';

test('Vietnam offset is +7h', () => {
  assert.equal(tzOffsetMinutes(new Date('2026-06-01T00:00:00Z'), VN), 420);
});

test('localToInstant interprets wall-clock time in the user timezone', () => {
  assert.equal(localToInstant('2026-11-29T08:15:00', VN)!.toISOString(), '2026-11-29T01:15:00.000Z');
  assert.equal(localToInstant('2026-11-29', VN)!.toISOString(), '2026-11-29T05:00:00.000Z');
  assert.equal(localToInstant('2026-11-29T08:15:00Z', VN)!.toISOString(), '2026-11-29T08:15:00.000Z');
  assert.equal(localToInstant('garbage', VN), null);
  assert.equal(localToInstant(null, VN), null);
});

test('monthKey uses local month boundaries', () => {
  // 2026-11-30T18:00Z is 2026-12-01 01:00 in Vietnam
  assert.equal(monthKey(new Date('2026-11-30T18:00:00Z'), VN), '2026-12');
  assert.equal(monthKey(new Date('2026-11-30T16:00:00Z'), VN), '2026-11');
});

test('monthRange and addMonths', () => {
  const { start, end } = monthRange('2026-12', VN);
  assert.equal(start.toISOString(), '2026-11-30T17:00:00.000Z');
  assert.equal(end.toISOString(), '2026-12-31T17:00:00.000Z');
  assert.equal(addMonths('2026-12', 1), '2027-01');
  assert.equal(addMonths('2026-01', -1), '2025-12');
  assert.equal(addMonths('2026-05', -17), '2024-12');
});
