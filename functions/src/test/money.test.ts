import { test } from 'node:test';
import assert from 'node:assert/strict';
import { approxEqualMinor, parseAmountText, toMinor } from '../lib/money.js';
import { normalizeMerchant } from '../lib/merchant.js';

test('parseAmountText handles Vietnamese shorthand', () => {
  const cases: [string, number][] = [
    ['45k', 45_000], ['45K', 45_000], ['45.000', 45_000], ['45,000', 45_000], ['45.000đ', 45_000],
    ['1,2tr', 1_200_000], ['1.5tr', 1_500_000], ['1tr2', 1_200_000], ['2 triệu', 2_000_000],
    ['2k5', 2_500], ['1.250.000', 1_250_000], ['3m', 3_000_000], ['150', 150], ['1 tỷ', 1_000_000_000],
  ];
  for (const [input, expected] of cases) assert.equal(parseAmountText(input, 'VND'), expected, input);
});

test('parseAmountText handles decimal currencies', () => {
  assert.equal(parseAmountText('12.50', 'USD'), 12.5);
  assert.equal(parseAmountText('$1,234.56', 'USD'), 1234.56);
  assert.equal(parseAmountText('1.234,56', 'EUR'), 1234.56);
  assert.equal(parseAmountText('abc'), null);
  assert.equal(parseAmountText(''), null);
});

test('toMinor respects currency decimals', () => {
  assert.equal(toMinor(45000, 'VND'), 45000);
  assert.equal(toMinor(12.5, 'USD'), 1250);
  assert.equal(toMinor(0.1 + 0.2, 'USD'), 30);
  assert.equal(toMinor(1.234, 'KWD'), 1234);
});

test('approxEqualMinor tolerates rounding', () => {
  assert.ok(approxEqualMinor(100_000, 100_500, 'VND'));
  assert.ok(!approxEqualMinor(100_000, 120_000, 'VND'));
});

test('normalizeMerchant strips diacritics and punctuation', () => {
  assert.equal(normalizeMerchant('  Phở Hòa - Q.1 '), 'pho-hoa-q-1');
  assert.equal(normalizeMerchant('Đông Á'), 'dong-a');
  assert.equal(normalizeMerchant(''), null);
  assert.equal(normalizeMerchant(null), null);
});
