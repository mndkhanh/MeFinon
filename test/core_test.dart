import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mefinon/core/dates.dart';
import 'package:mefinon/core/money.dart';
import 'package:mefinon/core/text.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('vi');
    await initializeDateFormatting('en');
  });

  group('Money.parse (mirrors functions/src/lib/money.ts)', () {
    const vnd = {
      '45k': 45000,
      '45K': 45000,
      '45.000': 45000,
      '45,000': 45000,
      '45.000đ': 45000,
      '1,2tr': 1200000,
      '1.5tr': 1500000,
      '1tr2': 1200000,
      '2 triệu': 2000000,
      '2k5': 2500,
      '1.250.000': 1250000,
      '3m': 3000000,
      '150': 150,
      '1 tỷ': 1000000000,
    };
    vnd.forEach((input, expected) {
      test('VND "$input"', () => expect(Money.parse(input, 'VND'), expected));
    });

    test('decimal currencies use minor units', () {
      expect(Money.parse('12.50', 'USD'), 1250);
      expect(Money.parse(r'$1,234.56', 'USD'), 123456);
      expect(Money.parse('1.234,56', 'EUR'), 123456);
      expect(Money.parse('0.1', 'USD'), 10);
    });

    test('invalid input', () {
      expect(Money.parse('', 'VND'), isNull);
      expect(Money.parse('abc', 'VND'), isNull);
      expect(Money.parse('12a', 'VND'), isNull);
    });
  });

  group('Money formatting', () {
    test('format VND and USD', () {
      expect(Money.format(1250000, 'VND'), contains('1.250.000'));
      expect(Money.format(1250000, 'VND'), contains('₫'));
      expect(Money.format(-45000, 'VND'), startsWith('-'));
      expect(Money.format(45000, 'VND', signed: true), startsWith('+'));
      expect(Money.format(1250, 'USD', locale: 'en_US'), r'$12.50');
    });

    test('compact', () {
      expect(Money.compact(1200000, 'VND'), '1,2tr');
      expect(Money.compact(450000, 'VND'), '450k');
      expect(Money.compact(25000000, 'VND'), '25tr');
      expect(Money.compact(2000000000, 'VND'), '2 tỷ');
      expect(Money.compact(-45000, 'VND'), '-45k');
    });

    test('toInput round-trips through parse', () {
      for (final (minor, cur) in [(45000, 'VND'), (1250, 'USD'), (1200, 'USD'), (99, 'USD')]) {
        expect(Money.parse(Money.toInput(minor, cur), cur), minor, reason: '$minor $cur');
      }
    });
  });

  group('TextUtil', () {
    test('normalizeMerchant matches the server implementation', () {
      expect(TextUtil.normalizeMerchant('  Phở Hòa - Q.1 '), 'pho-hoa-q-1');
      expect(TextUtil.normalizeMerchant('Đông Á'), 'dong-a');
      expect(TextUtil.normalizeMerchant('Highlands Coffee'), 'highlands-coffee');
      expect(TextUtil.normalizeMerchant('Bách Hóa Xanh'), 'bach-hoa-xanh');
      expect(TextUtil.normalizeMerchant('ỨNG DỤNG MOMO'), 'ung-dung-momo');
      expect(TextUtil.normalizeMerchant(''), isNull);
      expect(TextUtil.normalizeMerchant(null), isNull);
    });

    test('fuzzyContains ignores accents and case', () {
      expect(TextUtil.fuzzyContains('Cà phê sữa đá', 'ca phe'), isTrue);
      expect(TextUtil.fuzzyContains('Grab', 'GRAB'), isTrue);
      expect(TextUtil.fuzzyContains(null, 'x'), isFalse);
    });
  });

  group('Dates', () {
    test('month arithmetic', () {
      expect(Dates.addMonths('2026-12', 1), '2027-01');
      expect(Dates.addMonths('2026-01', -1), '2025-12');
      expect(Dates.daysInMonth('2026-02'), 28);
      expect(Dates.daysInMonth('2028-02'), 29);
      expect(Dates.monthKey(DateTime(2026, 3, 5)), '2026-03');
      expect(Dates.monthEnd('2026-12'), DateTime(2027));
    });
  });
}
