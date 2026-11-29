import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../debts/debts_screen.dart' show DebtTotalsCard;
import '../../ui/icons.dart';
import '../../ui/widgets.dart';
import '../capture/capture_sheet.dart';
import '../transactions/transaction_tile.dart';

/// Home (spec §9.1): net worth, month cash flow, budgets, category donut, trend, recent.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final month = ref.watch(selectedMonthProvider);
    final base = ref.watch(baseCurrencyProvider);
    final statsAsync = ref.watch(statsWindowProvider(month));
    final unread = ref.watch(unreadInsightsProvider);
    final hide = ref.watch(settingsProvider.select((v) => v.hideAmounts));

    return Scaffold(
      appBar: AppBar(
        title: const MonthSwitcher(),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: hide ? s.showAmounts : s.hideAmounts,
            icon: Icon(hide ? Icons.visibility_off : Icons.visibility),
            onPressed: () => ref.read(settingsProvider.notifier).setHideAmounts(!hide),
          ),
          IconButton(
            tooltip: s.insights,
            icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_outlined)),
            onPressed: () => context.push('/insights'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(statsWindowProvider(month)),
        child: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          const PendingReviewsBanner(),
          const _NetWorthCard(),
          const _DebtsSummary(),
          AsyncView(
            value: statsAsync,
            data: (window) {
              final current = window.last;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _CashFlowCard(stats: current, currency: base),
                const _BudgetsSummary(),
                SectionHeader(s.spendingByCategory),
                _CategoryDonut(stats: current, currency: base),
                SectionHeader(s.sixMonthTrend),
                _TrendChart(window: window.sublist(window.length - 6), currency: base),
              ]);
            },
          ),
          SectionHeader(s.recentTransactions, trailing: TextButton(onPressed: () => context.go('/transactions'), child: Text(s.seeAll))),
          const _RecentList(),
        ]),
      ),
    );
  }
}

class _NetWorthCard extends ConsumerWidget {
  const _NetWorthCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final t = Theme.of(context);
    final base = ref.watch(baseCurrencyProvider);
    final accounts = ref.watch(activeAccountsProvider).where((a) => a.type.isOwn).toList();
    final netWorth = ref.watch(netWorthProvider);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      color: t.colorScheme.primaryContainer,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/more/accounts'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.netWorth, style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onPrimaryContainer)),
            const SizedBox(height: 4),
            AmountText(netWorth, base, style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, color: t.colorScheme.onPrimaryContainer)),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final a in accounts)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Chip(
                      avatar: Icon(iconFor(a.icon), size: 18, color: Color(a.color)),
                      label: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('${a.name}  '),
                        AmountText(a.balance, a.currency, compact: true, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Shown only while someone owes you or you owe someone.
class _DebtsSummary extends ConsumerWidget {
  const _DebtsSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = ref.watch(baseCurrencyProvider);
    final t = debtTotals(ref.watch(activeAccountsProvider), base);
    if (t.owedToMe == 0 && t.iOwe == 0) return const SizedBox.shrink();
    return DebtTotalsCard(
      owedToMe: t.owedToMe,
      iOwe: t.iOwe,
      currency: base,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      onTap: () => context.push('/more/debts'),
    );
  }
}

class _CashFlowCard extends StatelessWidget {
  const _CashFlowCard({required this.stats, required this.currency});
  final MonthlyStats stats;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context);
    Widget cell(String label, int v, Color? color) => Expanded(
          child: Column(children: [
            Text(label, style: t.textTheme.labelMedium),
            const SizedBox(height: 4),
            FittedBox(child: AmountText(v, currency, style: t.textTheme.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w600))),
          ]),
        );
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Row(children: [
          cell(s.income, stats.incomeMinor, incomeColor),
          cell(s.spending, stats.expenseMinor, expenseColor),
          cell(s.net, stats.netMinor, stats.netMinor >= 0 ? incomeColor : expenseColor),
        ]),
      ),
    );
  }
}

class _BudgetsSummary extends ConsumerWidget {
  const _BudgetsSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final month = ref.watch(selectedMonthProvider);
    final budgets = ref.watch(budgetsProvider).value ?? const <Budget>[];
    final cats = ref.watch(categoryMapProvider);
    final stats = ref.watch(statsWindowProvider(month)).value?.last;
    if (budgets.isEmpty || stats == null) return const SizedBox.shrink();
    final rows = budgets.map((b) => (b: b, spent: stats.byCategory[b.categoryId] ?? 0)).toList()
      ..sort((a, b) => (b.spent / b.b.amountMinor).compareTo(a.spent / a.b.amountMinor));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(s.budgets, trailing: TextButton(onPressed: () => context.go('/plan'), child: Text(s.seeAll))),
      for (final r in rows.take(4)) BudgetBar(category: cats[r.b.categoryId], budget: r.b, spentMinor: r.spent),
    ]);
  }
}

class BudgetBar extends StatelessWidget {
  const BudgetBar({super.key, required this.category, required this.budget, required this.spentMinor, this.onTap});
  final Category? category;
  final Budget budget;
  final int spentMinor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context);
    final ratio = budget.amountMinor == 0 ? 0.0 : spentMinor / budget.amountMinor;
    final color = ratio >= 1 ? expenseColor : ratio >= 0.8 ? Colors.orange.shade700 : t.colorScheme.primary;
    return ListTile(
      onTap: onTap,
      leading: CategoryAvatar(category: category, size: 36),
      title: Row(children: [
        Expanded(child: Text(category?.name ?? s.unknownCategory, overflow: TextOverflow.ellipsis)),
        Text('${(ratio * 100).round()}%', style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      ]),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: ratio.clamp(0, 1).toDouble(), minHeight: 8, color: color, backgroundColor: color.withValues(alpha: 0.15)),
        ),
        const SizedBox(height: 4),
        Wrap(children: [
          AmountText(spentMinor, budget.currency, style: t.textTheme.bodySmall),
          Text(' / ', style: t.textTheme.bodySmall),
          AmountText(budget.amountMinor, budget.currency, style: t.textTheme.bodySmall),
        ]),
      ]),
    );
  }
}

class _CategoryDonut extends ConsumerStatefulWidget {
  const _CategoryDonut({required this.stats, required this.currency});
  final MonthlyStats stats;
  final String currency;

  @override
  ConsumerState<_CategoryDonut> createState() => _CategoryDonutState();
}

class _CategoryDonutState extends ConsumerState<_CategoryDonut> {
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cats = ref.watch(categoryMapProvider);
    final entries = widget.stats.byCategory.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<int>(0, (sum, e) => sum + e.value);
    if (total == 0) {
      return SizedBox(height: 120, child: EmptyState(icon: Icons.pie_chart_outline, title: s.noSpendingYet));
    }
    // Top 6 + "Other" keeps the chart readable.
    final top = entries.take(6).toList();
    final rest = entries.skip(6).fold<int>(0, (sum, e) => sum + e.value);
    final slices = [
      for (final e in top) (id: e.key, label: cats[e.key]?.name ?? s.uncategorized, value: e.value, color: Color(cats[e.key]?.color ?? 0xFF9E9E9E)),
      if (rest > 0) (id: '_rest', label: s.other, value: rest, color: const Color(0xFFBDBDBD)),
    ];
    final focus = _touched != null && _touched! < slices.length ? slices[_touched!] : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        SizedBox(
          width: 150,
          height: 150,
          child: Stack(alignment: Alignment.center, children: [
            PieChart(PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 44,
              pieTouchData: PieTouchData(touchCallback: (event, resp) {
                if (!event.isInterestedForInteractions || resp?.touchedSection == null) {
                  if (_touched != null) setState(() => _touched = null);
                  return;
                }
                setState(() => _touched = resp!.touchedSection!.touchedSectionIndex);
              }),
              sections: [
                for (var i = 0; i < slices.length; i++)
                  PieChartSectionData(value: slices[i].value.toDouble(), color: slices[i].color, radius: i == _touched ? 30 : 24, showTitle: false),
              ],
            )),
            Padding(
              padding: const EdgeInsets.all(48),
              child: FittedBox(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  AmountText(focus?.value ?? total, widget.currency, compact: true, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (focus != null) Text('${(focus.value * 100 / total).round()}%'),
                ]),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final sl in slices)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(color: sl.color, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(sl.label, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall)),
                  Text('${(sl.value * 100 / total).round()}%', style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.window, required this.currency});
  final List<MonthlyStats> window;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final maxV = window.fold<int>(0, (m, w) => [m, w.incomeMinor, w.expenseMinor].reduce((a, b) => a > b ? a : b));
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
      child: Column(children: [
        SizedBox(
          height: 180,
          child: BarChart(BarChartData(
            maxY: maxV == 0 ? 1 : maxV * 1.15,
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(Money.compact(rod.toY.round(), currency), const TextStyle(color: Colors.white)),
              ),
            ),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 44,
                  getTitlesWidget: (v, meta) => v == meta.max || v == 0
                      ? const SizedBox.shrink()
                      : Text(Money.compact(v.round(), currency), style: const TextStyle(fontSize: 10)),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  getTitlesWidget: (v, meta) {
                    final i = v.toInt();
                    if (i < 0 || i >= window.length) return const SizedBox.shrink();
                    return Text(Dates.shortMonth(window[i].month, locale), style: const TextStyle(fontSize: 11));
                  },
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < window.length; i++)
                BarChartGroupData(x: i, barsSpace: 3, barRods: [
                  BarChartRodData(toY: window[i].incomeMinor.toDouble(), color: incomeColor, width: 9, borderRadius: BorderRadius.circular(2)),
                  BarChartRodData(toY: window[i].expenseMinor.toDouble(), color: expenseColor, width: 9, borderRadius: BorderRadius.circular(2)),
                ]),
            ],
          )),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.circle, size: 10, color: incomeColor),
          Text(' ${s.income}   '),
          const Icon(Icons.circle, size: 10, color: expenseColor),
          Text(' ${s.spending}'),
        ]),
      ]),
    );
  }
}

class _RecentList extends ConsumerWidget {
  const _RecentList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    return AsyncView(
      value: ref.watch(recentTransactionsProvider),
      data: (list) => list.isEmpty
          ? EmptyState(icon: Icons.receipt_long_outlined, title: s.noTransactionsYet, message: s.noTransactionsHint)
          : Column(children: [for (final t in list) TransactionTile(txn: t)]),
    );
  }
}
