import 'package:intl/intl.dart';

/// Money helpers. Amounts are always stored as integer minor units of an
/// ISO-4217 currency (VND: 0 decimals, USD: 2). Never use doubles for storage.
class Money {
  Money._();

  static const _zeroDecimal = {'VND', 'JPY', 'KRW', 'IDR', 'CLP', 'ISK', 'KHR', 'LAK'};
  static const _threeDecimal = {'BHD', 'KWD', 'OMR', 'JOD', 'TND'};

  /// Currencies offered in pickers (base currency first is handled by callers).
  static const commonCurrencies = ['VND', 'USD', 'EUR', 'JPY', 'KRW', 'SGD', 'THB', 'CNY', 'GBP', 'AUD'];

  static int decimals(String currency) {
    final c = currency.toUpperCase();
    if (_zeroDecimal.contains(c)) return 0;
    if (_threeDecimal.contains(c)) return 3;
    return 2;
  }

  static int _factor(String currency) {
    var f = 1;
    for (var i = 0; i < decimals(currency); i++) {
      f *= 10;
    }
    return f;
  }

  static int toMinor(num major, String currency) => (major * _factor(currency)).round();

  static double toMajor(int minor, String currency) => minor / _factor(currency);

  static String symbol(String currency) => switch (currency.toUpperCase()) {
        'VND' => '₫',
        'USD' => r'$',
        'EUR' => '€',
        'JPY' || 'CNY' => '¥',
        'GBP' => '£',
        'KRW' => '₩',
        'THB' => '฿',
        _ => currency.toUpperCase(),
      };

  /// "1.250.000 ₫", "$12.50", "-45.000 ₫".
  static String format(int minor, String currency, {String locale = 'vi_VN', bool signed = false}) {
    final d = decimals(currency);
    final f = NumberFormat.currency(
      locale: currency == 'VND' ? 'vi_VN' : locale,
      symbol: symbol(currency),
      decimalDigits: d,
    );
    final s = f.format(toMajor(minor.abs(), currency));
    if (minor < 0) return '-$s';
    if (signed && minor > 0) return '+$s';
    return s;
  }

  /// Short form for charts and tight spaces: "1,2tr", "450k", "$1.2K".
  static String compact(int minor, String currency) {
    final major = toMajor(minor, currency);
    final neg = major < 0 ? '-' : '';
    final v = major.abs();
    if (currency == 'VND') {
      if (v >= 1e9) return '$neg${_trim(v / 1e9)} tỷ';
      if (v >= 1e6) return '$neg${_trim(v / 1e6)}tr';
      if (v >= 1e3) return '$neg${_trim(v / 1e3)}k';
      return '$neg${v.toStringAsFixed(0)}';
    }
    return '$neg${symbol(currency)}${NumberFormat.compact(locale: 'en').format(v)}';
  }

  static String _trim(double v) {
    final s = v.toStringAsFixed(v >= 100 ? 0 : 1);
    return (s.endsWith('.0') ? s.substring(0, s.length - 2) : s).replaceAll('.', ',');
  }

  static const _suffix = <String, int>{
    'k': 1000,
    'nghìn': 1000,
    'ngàn': 1000,
    'tr': 1000000,
    'triệu': 1000000,
    'm': 1000000,
    'tỷ': 1000000000,
    'ty': 1000000000,
    'b': 1000000000,
  };

  /// Parses user input into minor units. Mirrors the server parser:
  /// "45k", "45.000", "1,2tr", "1tr2", "2 triệu", "12.50" (USD). Returns null if invalid.
  static int? parse(String raw, String currency) {
    final major = parseMajor(raw, currency);
    if (major == null) return null;
    return toMinor(major, currency);
  }

  static double? parseMajor(String raw, String currency) {
    var s = raw.trim().replaceAll(RegExp(r'\s+'), '').toLowerCase();
    s = s.replaceAll(RegExp(r'[₫đ$€£¥]|vnd|usd|đồng|dong'), '');
    if (s.isEmpty) return null;

    final compound = RegExp(r'^(\d+)(tr|k|m|tỷ|ty)(\d+)$').firstMatch(s);
    if (compound != null) {
      final v = double.tryParse('${compound.group(1)}.${compound.group(3)}');
      return v == null ? null : v * _suffix[compound.group(2)]!;
    }
    final m = RegExp(r'^([\d.,]+)(k|nghìn|ngàn|tr|triệu|m|tỷ|ty|b)?$').firstMatch(s);
    if (m == null) return null;
    final suffix = m.group(2);
    final value = _parseNumber(m.group(1)!, suffix != null ? 'VND' : currency, suffix != null);
    if (value == null) return null;
    return suffix == null ? value : value * _suffix[suffix]!;
  }

  static double? _parseNumber(String num, String currency, bool hasSuffix) {
    final dots = '.'.allMatches(num).length;
    final commas = ','.allMatches(num).length;
    String normalized;
    if (dots > 0 && commas > 0) {
      final decimalIsComma = num.lastIndexOf(',') > num.lastIndexOf('.');
      normalized = decimalIsComma ? num.replaceAll('.', '').replaceFirst(',', '.') : num.replaceAll(',', '');
    } else if (dots > 0 || commas > 0) {
      final sep = dots > 0 ? '.' : ',';
      final count = dots > 0 ? dots : commas;
      final after = num.split(sep).last;
      final looksGrouped = count > 1 || (after.length == 3 && !hasSuffix);
      if (looksGrouped || (decimals(currency) == 0 && !hasSuffix)) {
        normalized = num.split(sep).join();
      } else {
        normalized = num.replaceFirst(sep, '.');
      }
    } else {
      normalized = num;
    }
    return double.tryParse(normalized);
  }

  /// Plain editable text for an amount field ("45000", "12.5").
  static String toInput(int minor, String currency) {
    final d = decimals(currency);
    if (d == 0) return '$minor';
    final v = toMajor(minor, currency);
    final s = v.toStringAsFixed(d);
    return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
  }
}
