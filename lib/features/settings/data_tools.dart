import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/money.dart';
import '../../core/text.dart';
import '../../data/ledger_repository.dart';
import '../../data/models.dart';

/// Export everything (F-DAT-1): transactions.csv + mefinon.json + receipt images, zipped.
Future<File> exportAll({
  required LedgerRepository repo,
  required FirebaseStorage storage,
  required Map<String, Category> categories,
  required Map<String, Account> accounts,
  bool includeImages = true,
  void Function(String step)? onProgress,
}) async {
  onProgress?.call('data');
  final data = await repo.exportAll();
  final txns = await repo.fetchTransactions(limit: 1000000);
  final archive = Archive()
    ..addFile(ArchiveFile.string('mefinon.json', const JsonEncoder.withIndent('  ').convert(data)))
    ..addFile(ArchiveFile.string('transactions.csv', transactionsToCsv(txns, categories: categories, accounts: accounts)));

  if (includeImages) {
    onProgress?.call('images');
    for (final r in data['receipts'] ?? const <Map<String, dynamic>>[]) {
      final paths = [r['storagePath'], ...(r['extraPaths'] as List? ?? const [])].whereType<String>();
      for (final p in paths) {
        try {
          final bytes = await storage.ref(p).getData(20 * 1024 * 1024);
          if (bytes != null) archive.addFile(ArchiveFile.bytes('receipts/${p.split('/').last}', bytes));
        } catch (_) {
          // Missing image: skip, the JSON still has the extracted data.
        }
      }
    }
  }
  onProgress?.call('zip');
  final bytes = ZipEncoder().encodeBytes(archive);
  final dir = await getTemporaryDirectory();
  final stamp = DateTime.now().toIso8601String().substring(0, 10);
  final file = File('${dir.path}/mefinon-export-$stamp.zip');
  await file.writeAsBytes(bytes, flush: true);
  return file;
}

const csvHeader = ['date', 'type', 'amount', 'currency', 'amount_base', 'account', 'to_account', 'category', 'merchant', 'note', 'tags', 'source', 'id'];

String transactionsToCsv(List<Txn> txns, {required Map<String, Category> categories, required Map<String, Account> accounts}) {
  final rows = <List<dynamic>>[
    csvHeader,
    for (final t in txns)
      [
        t.occurredAt.toIso8601String(),
        t.type.name,
        Money.toInput(t.amountMinor, t.currency),
        t.currency,
        t.amountBaseMinor,
        accounts[t.accountId]?.name ?? t.accountId,
        t.toAccountId == null ? '' : (accounts[t.toAccountId]?.name ?? t.toAccountId),
        t.categoryId == null ? '' : (categories[t.categoryId]?.name ?? t.categoryId),
        t.merchant ?? '',
        t.note ?? '',
        t.tags.join(' '),
        t.source.wire,
        t.id,
      ],
  ];
  return Csv().encode(rows);
}

/// A row parsed from an imported CSV, before it becomes a transaction.
class ImportRow {
  ImportRow({required this.date, required this.amountMinor, required this.type, this.merchant, this.note, this.categoryName, this.accountName, this.error});
  final DateTime? date;
  final int amountMinor;
  final TxType type;
  final String? merchant;
  final String? note;
  final String? categoryName;
  final String? accountName;
  final String? error;
  bool get ok => error == null && date != null && amountMinor > 0;
}

enum DateOrder { dmy, mdy, ymd }

class CsvMapping {
  CsvMapping({this.date, this.amount, this.debit, this.credit, this.merchant, this.note, this.category, this.type, this.account});
  int? date;
  int? amount; // signed: negative = expense
  int? debit; // money out column (bank statements)
  int? credit; // money in column
  int? merchant;
  int? note;
  int? category;
  int? type;
  int? account;

  bool get valid => date != null && (amount != null || debit != null || credit != null);
}

List<List<String>> decodeCsv(String text) {
  final rows = Csv().decode(text.replaceAll('\r\n', '\n'));
  return rows.map((r) => r.map((c) => '$c'.trim()).toList()).where((r) => r.any((c) => c.isNotEmpty)).toList();
}

/// Guesses columns from header names (English, Vietnamese, MeFinon export).
CsvMapping guessMapping(List<String> header) {
  int? find(List<String> names) {
    for (var i = 0; i < header.length; i++) {
      final h = TextUtil.removeDiacritics(header[i]).toLowerCase().trim();
      if (names.any((n) => h == n || h.contains(n))) return i;
    }
    return null;
  }

  final m = CsvMapping(
    date: find(['date', 'ngay', 'time', 'thoi gian']),
    amount: find(['amount', 'so tien', 'value', 'gia tri']),
    debit: find(['debit', 'withdrawal', 'ghi no', 'tien ra', 'chi']),
    credit: find(['credit', 'deposit', 'ghi co', 'tien vao', 'thu']),
    merchant: find(['merchant', 'payee', 'description', 'mo ta', 'noi dung', 'dien giai']),
    note: find(['note', 'memo', 'ghi chu']),
    category: find(['category', 'danh muc', 'loai chi']),
    type: find(['type', 'kieu']),
    account: find(['account', 'tai khoan', 'vi']),
  );
  // "amount_base" or "amount" — prefer the exact "amount" column from our own export.
  final exact = header.indexWhere((h) => h.trim().toLowerCase() == 'amount');
  if (exact >= 0) m.amount = exact;
  if (m.amount != null) {
    m.debit = null;
    m.credit = null;
  }
  if (m.note == m.merchant) m.note = null;
  return m;
}

DateTime? parseDate(String raw, DateOrder order) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final iso = DateTime.tryParse(s);
  if (iso != null) return iso.isUtc ? iso.toLocal() : iso;
  final m = RegExp(r'^(\d{1,4})[/.\-](\d{1,2})[/.\-](\d{1,4})(?:[ T](\d{1,2}):(\d{2})(?::(\d{2}))?)?').firstMatch(s);
  if (m == null) return null;
  final a = int.parse(m.group(1)!), b = int.parse(m.group(2)!), c = int.parse(m.group(3)!);
  int y, mo, d;
  if (m.group(1)!.length == 4) {
    (y, mo, d) = (a, b, c);
  } else {
    (y, mo, d) = switch (order) {
      DateOrder.mdy => (c, a, b),
      _ => (c, b, a),
    };
    if (y < 100) y += 2000;
  }
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  final h = int.tryParse(m.group(4) ?? '') ?? 12;
  final mi = int.tryParse(m.group(5) ?? '') ?? 0;
  final dt = DateTime(y, mo, d, h, mi);
  return dt.month == mo ? dt : null;
}

List<ImportRow> parseImport(List<List<String>> rows, CsvMapping map, {required String currency, required DateOrder order}) {
  String cell(List<String> r, int? i) => i == null || i >= r.length ? '' : r[i];
  final out = <ImportRow>[];
  for (final r in rows.skip(1)) {
    final date = parseDate(cell(r, map.date), order);
    int signed;
    if (map.amount != null) {
      final raw = cell(r, map.amount).replaceAll(' ', '');
      final neg = raw.startsWith('-') || (raw.startsWith('(') && raw.endsWith(')'));
      final v = Money.parse(raw.replaceAll(RegExp(r'[()\-+]'), ''), currency) ?? 0;
      signed = neg ? -v : v;
      final typeCell = TextUtil.removeDiacritics(cell(r, map.type)).toLowerCase();
      if (typeCell.contains('expense') || typeCell.contains('chi')) signed = -v;
      if (typeCell.contains('income') || typeCell.contains('thu')) signed = v;
      // Our own export stores positive amounts with an explicit type column.
      if (typeCell == 'transfer') signed = 0;
    } else {
      final debit = Money.parse(cell(r, map.debit).replaceAll('-', ''), currency) ?? 0;
      final credit = Money.parse(cell(r, map.credit).replaceAll('-', ''), currency) ?? 0;
      signed = credit - debit;
    }
    // Clip to the lengths firestore.rules accepts, so one long description can't fail the batch.
    final merchant = _clip(cell(r, map.merchant), 120);
    final note = _clip(cell(r, map.note), 1000);
    out.add(ImportRow(
      date: date,
      amountMinor: signed.abs(),
      type: signed < 0 ? TxType.expense : TxType.income,
      merchant: merchant.isEmpty ? null : merchant,
      note: note.isEmpty ? null : note,
      categoryName: cell(r, map.category).isEmpty ? null : cell(r, map.category),
      accountName: cell(r, map.account).isEmpty ? null : cell(r, map.account),
      error: date == null ? 'date' : (signed == 0 ? 'amount' : null),
    ));
  }
  return out;
}

String _clip(String s, int max) => s.length <= max ? s : s.substring(0, max);

/// Key used to skip rows that already exist (same day, amount and merchant).
String importKey(DateTime d, int amountMinor, String? merchant) =>
    '${d.year}-${d.month}-${d.day}|$amountMinor|${TextUtil.normalizeMerchant(merchant) ?? ''}';
