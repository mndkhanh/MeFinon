import 'package:intl/intl.dart';

/// Month keys ("yyyy-MM") and date helpers. Device local time is the user's time.
class Dates {
  Dates._();

  static String monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

  static DateTime monthStart(String key) {
    final p = key.split('-');
    return DateTime(int.parse(p[0]), int.parse(p[1]));
  }

  static DateTime monthEnd(String key) {
    final s = monthStart(key);
    return DateTime(s.year, s.month + 1);
  }

  static String addMonths(String key, int delta) => monthKey(DateTime(monthStart(key).year, monthStart(key).month + delta));

  static int daysInMonth(String key) => monthEnd(key).subtract(const Duration(days: 1)).day;

  static DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String monthLabel(String key, String locale) => DateFormat.yMMMM(locale).format(monthStart(key));

  static String shortMonth(String key, String locale) => DateFormat.MMM(locale).format(monthStart(key));

  static String dayHeader(DateTime d, String locale, {required String today, required String yesterday}) {
    final now = DateTime.now();
    final day = dayOnly(d);
    if (day == dayOnly(now)) return today;
    if (day == dayOnly(now.subtract(const Duration(days: 1)))) return yesterday;
    return DateFormat.yMMMEd(locale).format(d);
  }

  static String dateTime(DateTime d, String locale) => DateFormat.yMMMd(locale).add_Hm().format(d);

  static String date(DateTime d, String locale) => DateFormat.yMMMd(locale).format(d);
}
