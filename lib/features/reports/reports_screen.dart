import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/text.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';

enum ReportDimension { category, merchant, account, tag }

/// Number of months in the period; the previous period of equal length is used for comparison.
final _periodProvider = StateProvider<int>((_) => 1);
final _dimensionProvider = StateProvider<ReportDimension>((_) => ReportDimension.category);
final _typeProvider = StateProvider<TxType>((_) => TxType.expense);

/// Two equal periods ending with the current month.
final _reportTxProvider = FutureProvider.family<List<Txn>, int>((ref, months) {
  final now = Dates.monthKey(DateTime.now());
  final since = Dates.monthStart(Dates.addMonths(now, -(months * 2) + 1));
  return ref.watch(repoProvider).fetchTransactions(since: since, limit: 20000);
});

class ReportRow {
  ReportRow(this.key, this.label, this.current, this.previous, this.count);
  final String key;
  final String label;
  final int current;
  final int previous;
  final int count;
}

/// Pure aggregation so it can be unit-tested.
List<ReportRow> buildReport({
  required List<Txn> txns,
  required DateTime periodStart,
  required DateTime previousStart,
  required ReportDimension dimension,
  required TxType type,
  required String Function(String key) labelOf,
}) {
  final cur = <String, int>{};
  final prev = <String, int>{};
  final counts = <String, int>{};
  final labels = <String, String>{};
  for (final t in txns.where((t) => t.type == type)) {
    final keys = switch (dimension) {
      ReportDimension.category => [t.categoryId ?? '_none'],
      ReportDimension.account => [t.accountId],
      ReportDimension.merchant => [TextUtil.normalizeMerchant(t.merchant) ?? '_none'],
      ReportDimension.tag => t.tags.isEmpty ? ['_none'] : t.tags,
    };
    for (final k in keys) {
      if (dimension == ReportDimension.merchant && t.merchant != null) labels.putIfAbsent(k, () => t.merchant!);
      if (!t.occurredAt.isBefore(periodStart)) {
        cur[k] = (cur[k] ?? 0) + t.amountBaseMinor;
        counts[k] = (counts[k] ?? 0) + 1;
      } else if (!t.occurredAt.isBefore(previousStart)) {
        prev[k] = (prev[k] ?? 0) + t.amountBaseMinor;
      }
    }
  }
  final keys = {...cur.keys, ...prev.keys};
  return [
    for (final k in keys) ReportRow(k, labels[k] ?? labelOf(k), cur[k] ?? 0, prev[k] ?? 0, counts[k] ?? 0),
  ]..sort((a, b) => b.current.compareTo(a.current));
}

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final months = ref.watch(_periodProvider);
    final dim = ref.watch(_dimensionProvider);
    final type = ref.watch(_typeProvider);
    final base = ref.watch(baseCurrencyProvider);
    final cats = ref.watch(categoryMapProvider);
    final accounts = ref.watch(accountMapProvider);
    final nowKey = Dates.monthKey(DateTime.now());
    final periodStart = Dates.monthStart(Dates.addMonths(nowKey, -months + 1));
    final previousStart = Dates.monthStart(Dates.addMonths(nowKey, -(months * 2) + 1));

    String labelOf(String k) {
      if (k == '_none') {
        return switch (dim) {
          ReportDimension.tag => s.noTag,
          ReportDimension.merchant => s.noMerchant,
          _ => s.uncategorized,
        };
      }
      return switch (dim) {
        ReportDimension.category => cats[k]?.name ?? s.unknownCategory,
        ReportDimension.account => accounts[k]?.name ?? '?',
        ReportDimension.tag => '#$k',
        ReportDimension.merchant => k,
      };
    }

    return Scaffold(
      appBar: AppBar(title: Text(s.reports)),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in const [1, 3, 6, 12])
              ChoiceChip(label: Text(s.lastMonths(m)), selected: months == m, onSelected: (_) => ref.read(_periodProvider.notifier).state = m),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SegmentedButton<TxType>(
            segments: [ButtonSegment(value: TxType.expense, label: Text(s.spending)), ButtonSegment(value: TxType.income, label: Text(s.income))],
            selected: {type},
            onSelectionChanged: (v) => ref.read(_typeProvider.notifier).state = v.first,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SegmentedButton<ReportDimension>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: ReportDimension.category, label: Text(s.category)),
              ButtonSegment(value: ReportDimension.merchant, label: Text(s.merchant)),
              ButtonSegment(value: ReportDimension.account, label: Text(s.account)),
              ButtonSegment(value: ReportDimension.tag, label: Text(s.tag)),
            ],
            selected: {dim},
            onSelectionChanged: (v) => ref.read(_dimensionProvider.notifier).state = v.first,
          ),
        ),
        AsyncView(
          value: ref.watch(_reportTxProvider(months)),
          data: (txns) {
            final rows = buildReport(
              txns: txns,
              periodStart: periodStart,
              previousStart: previousStart,
              dimension: dim,
              type: type,
              labelOf: labelOf,
            );
            final total = rows.fold<int>(0, (a, r) => a + r.current);
            final prevTotal = rows.fold<int>(0, (a, r) => a + r.previous);
            if (rows.isEmpty) return Padding(padding: const EdgeInsets.only(top: 48), child: EmptyState(icon: Icons.bar_chart, title: s.noData));
            final maxV = rows.first.current == 0 ? 1 : rows.first.current;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Card(
                margin: const EdgeInsets.all(16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.total, style: Theme.of(context).textTheme.labelLarge),
                    AmountText(total, base, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    _Delta(current: total, previous: prevTotal, invert: type == TxType.expense, label: s.vsPreviousPeriod),
                    if (dim == ReportDimension.tag) Text(s.tagReportNote, style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
              ),
              for (final r in rows.where((r) => r.current > 0 || r.previous > 0))
                ListTile(
                  title: Row(children: [
                    Expanded(child: Text(r.label, overflow: TextOverflow.ellipsis)),
                    AmountText(r.current, base, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const SizedBox(height: 4),
                    LinearProgressIndicator(value: (r.current / maxV).clamp(0, 1).toDouble(), minHeight: 6, borderRadius: BorderRadius.circular(3)),
                    const SizedBox(height: 4),
                    Row(children: [
                      Text(s.countTransactions(r.count), style: Theme.of(context).textTheme.bodySmall),
                      const Spacer(),
                      _Delta(current: r.current, previous: r.previous, invert: type == TxType.expense),
                    ]),
                  ]),
                ),
            ]);
          },
        ),
      ]),
    );
  }
}

class _Delta extends StatelessWidget {
  const _Delta({required this.current, required this.previous, required this.invert, this.label});
  final int current;
  final int previous;
  final bool invert; // for spending, going up is bad
  final String? label;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (previous == 0) return Text(current == 0 ? '' : s.newThisPeriod, style: Theme.of(context).textTheme.bodySmall);
    final pct = ((current - previous) * 100 / previous).round();
    final up = pct > 0;
    final good = invert ? !up : up;
    final color = pct == 0 ? null : (good ? incomeColor : expenseColor);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(up ? Icons.arrow_upward : Icons.arrow_downward, size: 14, color: color),
      Text('${pct.abs()}%${label == null ? '' : ' $label'}', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color)),
    ]);
  }
}
