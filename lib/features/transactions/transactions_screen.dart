import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';
import 'transaction_filter.dart';
import 'transaction_tile.dart';

/// All transactions in the selected month, or a search across history when filtering.
final _filterProvider = StateProvider<TxFilter>((_) => const TxFilter());

/// History used for search: last ~5000 transactions, fetched when a search starts.
final _searchPoolProvider = FutureProvider<List<Txn>>((ref) => ref.watch(repoProvider).fetchTransactions());

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final _search = TextEditingController();
  final _selected = <String>{};
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _deleteSelected() async {
    final s = S.of(context);
    if (!await confirmDialog(context, title: s.deleteTransactionsTitle(_selected.length), destructive: true, confirmLabel: s.delete)) return;
    await ref.read(repoProvider).deleteTransactions(_selected.toList());
    if (!mounted) return;
    setState(_selected.clear);
    ref.invalidate(_searchPoolProvider);
    showSnack(context, s.deleted);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final filter = ref.watch(_filterProvider);
    final month = ref.watch(selectedMonthProvider);
    final cats = ref.watch(categoryMapProvider);
    final searchMode = _searching && !filter.isEmpty;
    final source = searchMode ? ref.watch(_searchPoolProvider) : ref.watch(monthTransactionsProvider(month));

    return Scaffold(
      appBar: _selected.isNotEmpty
          ? AppBar(
              leading: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_selected.clear)),
              title: Text(s.selectedCount(_selected.length)),
              actions: [IconButton(tooltip: s.delete, icon: const Icon(Icons.delete_outline), onPressed: _deleteSelected)],
            )
          : AppBar(
              title: _searching
                  ? TextField(
                      controller: _search,
                      autofocus: true,
                      decoration: InputDecoration(hintText: s.searchHint, border: InputBorder.none),
                      onChanged: (v) => ref.read(_filterProvider.notifier).state = filter.copyWith(query: v),
                    )
                  : const MonthSwitcher(),
              centerTitle: !_searching,
              actions: [
                IconButton(
                  tooltip: _searching ? s.close : s.search,
                  icon: Icon(_searching ? Icons.close : Icons.search),
                  onPressed: () => setState(() {
                    _searching = !_searching;
                    if (!_searching) {
                      _search.clear();
                      ref.read(_filterProvider.notifier).state = const TxFilter();
                    } else {
                      ref.invalidate(_searchPoolProvider);
                    }
                  }),
                ),
                IconButton(
                  tooltip: s.filters,
                  icon: Badge(isLabelVisible: filter.activeCount > 0, label: Text('${filter.activeCount}'), child: const Icon(Icons.filter_list)),
                  onPressed: () async {
                    final f = await showModalBottomSheet<TxFilter>(
                      context: context,
                      isScrollControlled: true,
                      showDragHandle: true,
                      builder: (_) => _FilterSheet(initial: filter),
                    );
                    if (f != null) {
                      ref.read(_filterProvider.notifier).state = f.copyWith(query: _search.text);
                      if (!f.isEmpty && !_searching) {
                        setState(() => _searching = true);
                        ref.invalidate(_searchPoolProvider);
                      }
                    }
                  },
                ),
              ],
            ),
      body: AsyncView(
        value: source,
        data: (all) {
          final list = all.where((t) => filter.matches(t, categories: cats)).toList();
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.search_off,
              title: filter.isEmpty ? s.noTransactionsThisMonth : s.noMatches,
              message: filter.isEmpty ? s.noTransactionsHint : null,
            );
          }
          final groups = groupByDay(list);
          final base = ref.watch(baseCurrencyProvider);
          final totalIn = list.where((t) => t.type == TxType.income).fold<int>(0, (a, t) => a + t.amountBaseMinor);
          final totalOut = list.where((t) => t.type == TxType.expense).fold<int>(0, (a, t) => a + t.amountBaseMinor);
          final locale = Localizations.localeOf(context).toLanguageTag();
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: groups.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Row(children: [
                    Expanded(child: Text(s.countTransactions(list.length), style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis)),
                    Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(children: [
                          AmountText(totalIn, base, signed: true, colored: true, style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(width: 12),
                          AmountText(-totalOut, base, colored: true, style: Theme.of(context).textTheme.bodySmall),
                        ]),
                      ),
                    ),
                  ]),
                );
              }
              final g = groups[i - 1];
              final dayNet = g.items.fold<int>(0, (a, t) => a + t.signedBase);
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(children: [
                    Expanded(child: Text(Dates.dayHeader(g.day, locale, today: s.today, yesterday: s.yesterday), style: Theme.of(context).textTheme.labelLarge)),
                    AmountText(dayNet, base, signed: true, style: Theme.of(context).textTheme.labelMedium),
                  ]),
                ),
                for (final t in g.items)
                  TransactionTile(
                    txn: t,
                    selected: _selected.contains(t.id),
                    onTap: _selected.isEmpty ? null : () => setState(() => _selected.contains(t.id) ? _selected.remove(t.id) : _selected.add(t.id)),
                    onLongPress: () => setState(() => _selected.add(t.id)),
                  ),
              ]);
            },
          );
        },
      ),
    );
  }
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet({required this.initial});
  final TxFilter initial;

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late TxFilter f = widget.initial;
  late final _min = TextEditingController(text: f.minMinor == null ? '' : Money.toInput(f.minMinor!, ref.read(baseCurrencyProvider)));
  late final _max = TextEditingController(text: f.maxMinor == null ? '' : Money.toInput(f.maxMinor!, ref.read(baseCurrencyProvider)));
  late final _tag = TextEditingController(text: f.tag ?? '');

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    _tag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final base = ref.watch(baseCurrencyProvider);
    final cats = ref.watch(categoriesProvider).value ?? const <Category>[];
    final accounts = ref.watch(activeAccountsProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.filters, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          SegmentedButton<TxType?>(
            segments: [
              ButtonSegment(value: null, label: Text(s.all)),
              ButtonSegment(value: TxType.expense, label: Text(s.expense)),
              ButtonSegment(value: TxType.income, label: Text(s.incomeType)),
              ButtonSegment(value: TxType.transfer, label: Text(s.transfer)),
            ],
            selected: {f.type},
            onSelectionChanged: (v) => setState(() => f = v.first == null ? f.copyWith(clearType: true) : f.copyWith(type: v.first)),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: f.categoryId,
            decoration: InputDecoration(labelText: s.category),
            items: [
              DropdownMenuItem(value: null, child: Text(s.all)),
              for (final c in cats.where((c) => !c.archived)) DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            onChanged: (v) => setState(() => f = v == null ? f.copyWith(clearCategory: true) : f.copyWith(categoryId: v)),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: f.accountId,
            decoration: InputDecoration(labelText: s.account),
            items: [
              DropdownMenuItem(value: null, child: Text(s.all)),
              for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => setState(() => f = v == null ? f.copyWith(clearAccount: true) : f.copyWith(accountId: v)),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: _min, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: s.minAmount))),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: _max, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: s.maxAmount))),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _tag, decoration: InputDecoration(labelText: s.tag, prefixText: '#')),
          const SizedBox(height: 20),
          Row(children: [
            TextButton(onPressed: () => Navigator.pop(context, const TxFilter()), child: Text(s.clearAll)),
            const Spacer(),
            FilledButton(
              onPressed: () {
                final min = _min.text.trim().isEmpty ? null : Money.parse(_min.text, base);
                final max = _max.text.trim().isEmpty ? null : Money.parse(_max.text, base);
                final tag = _tag.text.trim().replaceFirst('#', '');
                var out = f.copyWith(clearAmounts: true, clearTag: true);
                out = out.copyWith(minMinor: min, maxMinor: max, tag: tag.isEmpty ? null : tag);
                Navigator.pop(context, out);
              },
              child: Text(s.apply),
            ),
          ]),
        ]),
      ),
    );
  }
}
