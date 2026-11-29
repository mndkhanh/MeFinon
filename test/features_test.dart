import 'package:flutter_test/flutter_test.dart';
import 'package:mefinon/data/models.dart';
import 'package:mefinon/features/reports/reports_screen.dart';
import 'package:mefinon/features/settings/data_tools.dart';
import 'package:mefinon/features/transactions/transaction_filter.dart';
import 'package:mefinon/features/transactions/tx_form.dart';
import 'package:mefinon/l10n/strings_en.dart';

Txn tx({
  String id = 't',
  TxType type = TxType.expense,
  int amount = 50000,
  String? categoryId = 'food',
  String accountId = 'cash',
  String? merchant,
  String? note,
  List<String> tags = const [],
  DateTime? at,
}) =>
    Txn(
      id: id,
      type: type,
      amountMinor: amount,
      currency: 'VND',
      amountBaseMinor: amount,
      accountId: accountId,
      occurredAt: at ?? DateTime(2026, 11, 10, 9),
      categoryId: categoryId,
      merchant: merchant,
      note: note,
      tags: tags,
    );

void main() {
  final cats = {'food': const Category(id: 'food', name: 'Ăn uống', kind: CategoryKind.expense)};

  group('TxFilter', () {
    test('text search matches merchant, note, category and items without accents', () {
      final t = tx(merchant: 'Highlands Coffee', note: 'họp với khách');
      expect(const TxFilter(query: 'highlands').matches(t, categories: cats), isTrue);
      expect(const TxFilter(query: 'hop voi').matches(t, categories: cats), isTrue);
      expect(const TxFilter(query: 'an uong').matches(t, categories: cats), isTrue);
      expect(const TxFilter(query: 'grab').matches(t, categories: cats), isFalse);
    });

    test('structured filters', () {
      final t = tx(amount: 120000, tags: const ['work']);
      expect(const TxFilter(minMinor: 100000).matches(t, categories: cats), isTrue);
      expect(const TxFilter(maxMinor: 100000).matches(t, categories: cats), isFalse);
      expect(const TxFilter(type: TxType.income).matches(t, categories: cats), isFalse);
      expect(const TxFilter(tag: 'work').matches(t, categories: cats), isTrue);
      expect(const TxFilter(accountId: 'bank').matches(t, categories: cats), isFalse);
    });

    test('account filter includes incoming transfers', () {
      final t = Txn(
        id: 'x', type: TxType.transfer, amountMinor: 1, currency: 'VND', amountBaseMinor: 1,
        accountId: 'bank', toAccountId: 'cash', occurredAt: DateTime(2026),
      );
      expect(const TxFilter(accountId: 'cash').matches(t, categories: cats), isTrue);
    });

    test('groupByDay keeps order and splits days', () {
      final groups = groupByDay([
        tx(id: 'a', at: DateTime(2026, 11, 10, 20)),
        tx(id: 'b', at: DateTime(2026, 11, 10, 8)),
        tx(id: 'c', at: DateTime(2026, 11, 9, 23)),
      ]);
      expect(groups.length, 2);
      expect(groups.first.items.map((t) => t.id), ['a', 'b']);
    });
  });

  group('TxFormData', () {
    final s = SEn();

    test('validation', () {
      final f = TxFormData(currency: 'VND');
      expect(f.validate(s, 'VND'), s.errorAmountRequired);
      f.amountMinor = 1000;
      expect(f.validate(s, 'VND'), s.errorAccountRequired);
      f.accountId = 'cash';
      expect(f.validate(s, 'VND'), isNull);
      f.type = TxType.transfer;
      expect(f.validate(s, 'VND'), s.errorToAccount);
      f.toAccountId = 'cash';
      expect(f.validate(s, 'VND'), s.errorToAccount);
      f.toAccountId = 'bank';
      expect(f.validate(s, 'VND'), isNull);
    });

    test('foreign currency converts to base and requires a rate', () {
      final f = TxFormData(currency: 'USD', amountMinor: 1250, accountId: 'cash');
      expect(f.validate(s, 'VND'), s.errorFxRate);
      f.fxRate = 25400;
      expect(f.validate(s, 'VND'), isNull);
      expect(f.amountBase('VND'), 317500);
      final t = f.toTxn('VND');
      expect(t.amountBaseMinor, 317500);
      expect(t.fxRateToBase, 25400);
    });

    test('transfers drop the category', () {
      final f = TxFormData(currency: 'VND', amountMinor: 1, accountId: 'a', toAccountId: 'b', categoryId: 'food', type: TxType.transfer);
      expect(f.toTxn('VND').categoryId, isNull);
      expect(f.toTxn('VND').toMap(merchantNormalized: null)['categoryId'], isNull);
    });
  });

  group('CSV import', () {
    test('bank statement with debit/credit columns and Vietnamese headers', () {
      final rows = decodeCsv('Ngày,Mô tả,Ghi nợ,Ghi có\n'
          '05/11/2026,GRAB*RIDE,32.000,\n'
          '06/11/2026,Luong T11,,25.000.000\n'
          'bad,row,,\n');
      final map = guessMapping(rows.first);
      expect(map.date, 0);
      expect(map.merchant, 1);
      expect(map.debit, 2);
      expect(map.credit, 3);
      final parsed = parseImport(rows, map, currency: 'VND', order: DateOrder.dmy);
      expect(parsed.length, 3);
      expect(parsed[0].ok, isTrue);
      expect(parsed[0].type, TxType.expense);
      expect(parsed[0].amountMinor, 32000);
      expect(parsed[0].date, DateTime(2026, 11, 5, 12));
      expect(parsed[1].type, TxType.income);
      expect(parsed[1].amountMinor, 25000000);
      expect(parsed[2].ok, isFalse);
    });

    test('signed amount column and ISO dates', () {
      final rows = decodeCsv('date,amount,description\n2026-11-05,-45000,Coffee\n2026-11-06,100000,Refund\n');
      final parsed = parseImport(rows, guessMapping(rows.first), currency: 'VND', order: DateOrder.dmy);
      expect(parsed.map((p) => p.type), [TxType.expense, TxType.income]);
      expect(parsed.map((p) => p.amountMinor), [45000, 100000]);
    });

    test('round-trips a MeFinon export (positive amount + type column)', () {
      final csv = transactionsToCsv(
        [tx(merchant: 'Grab', amount: 32000), tx(id: 'i', type: TxType.income, categoryId: null, amount: 1000000)],
        categories: cats,
        accounts: const {},
      );
      final rows = decodeCsv(csv);
      final parsed = parseImport(rows, guessMapping(rows.first), currency: 'VND', order: DateOrder.dmy);
      expect(parsed.map((p) => p.type), [TxType.expense, TxType.income]);
      expect(parsed.map((p) => p.amountMinor), [32000, 1000000]);
      expect(parsed.first.merchant, 'Grab');
      expect(parsed.first.categoryName, 'Ăn uống');
    });

    test('parseDate handles orders and rejects impossible dates', () {
      expect(parseDate('05/11/2026', DateOrder.dmy), DateTime(2026, 11, 5, 12));
      expect(parseDate('11/05/2026', DateOrder.mdy), DateTime(2026, 11, 5, 12));
      expect(parseDate('31/02/2026', DateOrder.dmy), isNull);
      expect(parseDate('05-11-26 14:30', DateOrder.dmy), DateTime(2026, 11, 5, 14, 30));
      expect(parseDate('', DateOrder.dmy), isNull);
    });

    test('long descriptions are clipped to rule limits', () {
      final rows = decodeCsv(['date,amount,description', '2026-11-05,-1000,${'x' * 300}'].join(String.fromCharCode(10)));
      final parsed = parseImport(rows, guessMapping(rows.first), currency: 'VND', order: DateOrder.dmy);
      expect(parsed.single.merchant!.length, 120);
    });

    test('importKey ignores time and merchant accents', () {
      expect(importKey(DateTime(2026, 1, 1, 8), 100, 'Phở Hòa'), importKey(DateTime(2026, 1, 1, 22), 100, 'pho hoa'));
    });
  });

  group('Reports', () {
    test('current vs previous period by category and tag', () {
      final txns = [
        tx(amount: 100, at: DateTime(2026, 11, 3), tags: const ['trip', 'work']),
        tx(amount: 50, at: DateTime(2026, 10, 3)),
        tx(amount: 70, categoryId: 'transport', at: DateTime(2026, 11, 4)),
        tx(amount: 999, type: TxType.income, at: DateTime(2026, 11, 4)),
        tx(amount: 5, at: DateTime(2026, 8, 1)), // before both periods
      ];
      final rows = buildReport(
        txns: txns,
        periodStart: DateTime(2026, 11),
        previousStart: DateTime(2026, 10),
        dimension: ReportDimension.category,
        type: TxType.expense,
        labelOf: (k) => k,
      );
      expect(rows.map((r) => r.key), ['food', 'transport']);
      expect(rows.first.current, 100);
      expect(rows.first.previous, 50);
      expect(rows.first.count, 1);

      final tags = buildReport(
        txns: txns,
        periodStart: DateTime(2026, 11),
        previousStart: DateTime(2026, 10),
        dimension: ReportDimension.tag,
        type: TxType.expense,
        labelOf: (k) => k,
      );
      expect({for (final r in tags) r.key: r.current}, {'trip': 100, 'work': 100, '_none': 70});
    });
  });
}
