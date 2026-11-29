import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';
import 'data_tools.dart';

/// CSV import (F-DAT-2) from a bank statement, another app, a spreadsheet or a MeFinon export.
class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  List<List<String>>? _rows;
  CsvMapping _map = CsvMapping();
  DateOrder _order = DateOrder.dmy;
  String? _accountId;
  bool _skipDuplicates = true;
  bool _busy = false;
  String? _fileName;

  Future<void> _pick() async {
    final s = S.of(context);
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['csv', 'txt']);
    if (files.isEmpty) return;
    try {
      final bytes = await files.first.readAsBytes();
      var text = utf8.decode(bytes, allowMalformed: true);
      if (text.startsWith('﻿')) text = text.substring(1);
      final rows = decodeCsv(text);
      if (rows.length < 2) {
        if (mounted) showSnack(context, s.csvEmpty);
        return;
      }
      setState(() {
        _rows = rows;
        _map = guessMapping(rows.first);
        _fileName = files.first.name;
      });
    } catch (e) {
      if (mounted) showSnack(context, '${s.csvInvalid}: $e');
    }
  }

  Future<void> _import(List<ImportRow> parsed) async {
    final s = S.of(context);
    final base = ref.read(baseCurrencyProvider);
    final repo = ref.read(repoProvider);
    final cats = ref.read(categoriesProvider).value ?? const <Category>[];
    final accounts = ref.read(activeAccountsProvider);
    final rules = {for (final r in ref.read(merchantRulesProvider).value ?? const <MerchantRule>[]) r.merchantNormalized: r.categoryId};
    setState(() => _busy = true);
    try {
      final existing = <String>{};
      if (_skipDuplicates) {
        final dates = parsed.where((p) => p.ok).map((p) => p.date!).toList()..sort();
        if (dates.isNotEmpty) {
          final old = await repo.fetchTransactions(since: dates.first.subtract(const Duration(days: 1)), limit: 50000);
          existing.addAll(old.map((t) => importKey(t.occurredAt, t.amountMinor, t.merchant)));
        }
      }
      final txns = <Txn>[];
      var skipped = 0;
      for (final p in parsed.where((p) => p.ok)) {
        final key = importKey(p.date!, p.amountMinor, p.merchant);
        if (_skipDuplicates && !existing.add(key)) {
          skipped++;
          continue;
        }
        final kind = p.type == TxType.income ? CategoryKind.income : CategoryKind.expense;
        String? categoryId;
        if (p.categoryName != null) {
          categoryId = cats.where((c) => c.kind == kind && TextUtil.removeDiacritics(c.name).toLowerCase() == TextUtil.removeDiacritics(p.categoryName!).toLowerCase()).firstOrNull?.id;
        }
        categoryId ??= rules[TextUtil.normalizeMerchant(p.merchant)];
        final accountId = (p.accountName == null ? null : accounts.where((a) => a.name.toLowerCase() == p.accountName!.toLowerCase()).firstOrNull?.id) ?? _accountId!;
        txns.add(Txn(
          id: '',
          type: p.type,
          amountMinor: p.amountMinor,
          currency: base,
          amountBaseMinor: p.amountMinor,
          accountId: accountId,
          occurredAt: p.date!,
          categoryId: categoryId,
          merchant: p.merchant,
          note: p.note,
          source: TxSource.import,
        ));
      }
      await repo.saveTransactions(txns, learnCategory: false);
      if (!mounted) return;
      showSnack(context, s.importDone(txns.length, skipped));
      context.pop();
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final base = ref.watch(baseCurrencyProvider);
    final accounts = ref.watch(activeAccountsProvider);
    _accountId ??= accounts.where((a) => a.type.isOwn).firstOrNull?.id ?? accounts.firstOrNull?.id;
    final rows = _rows;
    final parsed = rows == null || !_map.valid ? const <ImportRow>[] : parseImport(rows, _map, currency: base, order: _order);
    final ok = parsed.where((p) => p.ok).toList();
    final locale = Localizations.localeOf(context).toLanguageTag();

    Widget column(String label, int? value, void Function(int?) set) => DropdownButtonFormField<int?>(
          isExpanded: true,
          initialValue: value,
          decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder()),
          items: [
            DropdownMenuItem(value: null, child: Text(s.none)),
            for (var i = 0; i < rows!.first.length; i++) DropdownMenuItem(value: i, child: Text(rows.first[i].isEmpty ? '#${i + 1}' : rows.first[i], overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => set(v)),
        );

    return Scaffold(
      appBar: AppBar(title: Text(s.importCsv)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(s.importCsvHint),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _pick, icon: const Icon(Icons.upload_file), label: Text(_fileName ?? s.chooseFile)),
        if (rows != null) ...[
          const SizedBox(height: 20),
          Text(s.columnMapping, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Column(spacing: 10, children: [
            column(s.date, _map.date, (v) => _map.date = v),
            column(s.amountSigned, _map.amount, (v) => _map.amount = v),
            if (_map.amount == null) ...[
              column(s.moneyOut, _map.debit, (v) => _map.debit = v),
              column(s.moneyIn, _map.credit, (v) => _map.credit = v),
            ],
            column(s.merchant, _map.merchant, (v) => _map.merchant = v),
            column(s.note, _map.note, (v) => _map.note = v),
            column(s.category, _map.category, (v) => _map.category = v),
            column(s.type, _map.type, (v) => _map.type = v),
            column(s.account, _map.account, (v) => _map.account = v),
          ]),
          const SizedBox(height: 12),
          SegmentedButton<DateOrder>(
            segments: const [
              ButtonSegment(value: DateOrder.dmy, label: Text('DD/MM/YYYY')),
              ButtonSegment(value: DateOrder.mdy, label: Text('MM/DD/YYYY')),
            ],
            selected: {_order == DateOrder.ymd ? DateOrder.dmy : _order},
            onSelectionChanged: (v) => setState(() => _order = v.first),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _accountId,
            decoration: InputDecoration(labelText: s.importIntoAccount, border: const OutlineInputBorder()),
            items: [for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name))],
            onChanged: (v) => setState(() => _accountId = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.skipDuplicates),
            value: _skipDuplicates,
            onChanged: (v) => setState(() => _skipDuplicates = v),
          ),
          const Divider(),
          Text(s.importPreview(ok.length, parsed.length - ok.length), style: Theme.of(context).textTheme.titleSmall),
          for (final p in parsed.take(20))
            ListTile(
              dense: true,
              leading: Icon(p.ok ? Icons.check_circle_outline : Icons.error_outline, color: p.ok ? incomeColor : expenseColor),
              title: Text(p.merchant ?? p.note ?? '—', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(p.date == null ? s.invalidDate : Dates.date(p.date!, locale)),
              trailing: Text(Money.format(p.type == TxType.expense ? -p.amountMinor : p.amountMinor, base)),
            ),
        ],
      ]),
      bottomNavigationBar: rows == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _busy || ok.isEmpty || _accountId == null ? null : () => _import(parsed),
                  child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(s.importN(ok.length)),
                ),
              ),
            ),
    );
  }
}
