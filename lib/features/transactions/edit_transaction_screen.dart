import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';
import 'tx_form.dart';

/// Manual add / edit (F-LED-1, F-LED-3) with split support (F-LED-5).
class EditTransactionScreen extends ConsumerStatefulWidget {
  const EditTransactionScreen({super.key, this.transactionId, this.initialType});
  final String? transactionId;
  final TxType? initialType;

  @override
  ConsumerState<EditTransactionScreen> createState() => _EditTransactionScreenState();
}

class _EditTransactionScreenState extends ConsumerState<EditTransactionScreen> {
  TxFormData? _data;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.transactionId == null) {
      _data = TxFormData(currency: ref.read(baseCurrencyProvider), type: widget.initialType ?? TxType.expense);
    }
  }

  Future<void> _save() async {
    final s = S.of(context);
    final base = ref.read(baseCurrencyProvider);
    final d = _data!;
    final err = d.validate(s, base);
    if (err != null) {
      showSnack(context, err);
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(repoProvider).saveTransaction(d.toTxn(base, correctedFields: d.ai?.correctedFields ?? const []));
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _split() async {
    final s = S.of(context);
    final base = ref.read(baseCurrencyProvider);
    final d = _data!;
    if (d.validate(s, base) != null || d.type == TxType.transfer) {
      showSnack(context, d.type == TxType.transfer ? s.cannotSplitTransfer : s.errorAmountRequired);
      return;
    }
    final parts = await showModalBottomSheet<List<({String categoryId, int amountMinor})>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SplitSheet(total: d.amountMinor!, currency: d.currency, kind: d.type == TxType.income ? CategoryKind.income : CategoryKind.expense, firstCategoryId: d.categoryId),
    );
    if (parts == null || parts.length < 2 || !mounted) return;
    setState(() => _saving = true);
    try {
      final group = d.splitGroupId ?? const Uuid().v4();
      final txns = <Txn>[];
      for (var i = 0; i < parts.length; i++) {
        final p = parts[i];
        final copy = TxFormData.fromTxn(d.toTxn(base))
          ..id = i == 0 ? d.id : ''
          ..categoryId = p.categoryId
          ..amountMinor = p.amountMinor
          ..splitGroupId = group
          ..lineItems = i == 0 ? d.lineItems : const [];
        txns.add(copy.toTxn(base));
      }
      await ref.read(repoProvider).saveTransactions(txns);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_data == null) {
      final async = ref.watch(transactionProvider(widget.transactionId!));
      return Scaffold(
        appBar: AppBar(title: Text(s.editTransaction)),
        body: AsyncView(
          value: async,
          data: (t) {
            if (t == null) return EmptyState(icon: Icons.delete_outline, title: s.transactionNotFound);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _data == null) setState(() => _data = TxFormData.fromTxn(t));
            });
            return const Center(child: CircularProgressIndicator());
          },
        ),
      );
    }
    final editing = _data!.id.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? s.editTransaction : s.newTransaction),
        actions: [
          IconButton(tooltip: s.split, icon: const Icon(Icons.call_split), onPressed: _saving ? null : _split),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [TxForm(data: _data!)]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _saving ? null : _save,
            child: _saving ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(s.save),
          ),
        ),
      ),
    );
  }
}

/// Splits one amount across categories; the parts must add up to the total.
class SplitSheet extends ConsumerStatefulWidget {
  const SplitSheet({super.key, required this.total, required this.currency, required this.kind, this.firstCategoryId});
  final int total;
  final String currency;
  final CategoryKind kind;
  final String? firstCategoryId;

  @override
  ConsumerState<SplitSheet> createState() => _SplitSheetState();
}

class _SplitRow {
  _SplitRow(this.categoryId, int? minor, String currency)
      : amount = TextEditingController(text: minor == null ? '' : Money.toInput(minor, currency));
  String? categoryId;
  final TextEditingController amount;
}

class _SplitSheetState extends ConsumerState<SplitSheet> {
  late final List<_SplitRow> _rows = [
    _SplitRow(widget.firstCategoryId, widget.total, widget.currency),
    _SplitRow(null, null, widget.currency),
  ];

  @override
  void dispose() {
    for (final r in _rows) {
      r.amount.dispose();
    }
    super.dispose();
  }

  int get _allocated => _rows.fold(0, (s, r) => s + (Money.parse(r.amount.text, widget.currency) ?? 0));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cats = ref.watch(categoriesProvider).value ?? const <Category>[];
    final catMap = ref.watch(categoryMapProvider);
    final remaining = widget.total - _allocated;
    final valid = remaining == 0 && _rows.every((r) => r.categoryId != null && (Money.parse(r.amount.text, widget.currency) ?? 0) > 0);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(s.splitTitle, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(s.splitRemaining(Money.format(remaining, widget.currency)),
            style: TextStyle(color: remaining == 0 ? incomeColor : expenseColor, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        for (final (i, r) in _rows.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: CategoryAvatar(category: catMap[r.categoryId], size: 22),
                  label: Text(catMap[r.categoryId]?.name ?? s.chooseCategory, overflow: TextOverflow.ellipsis),
                  onPressed: () async {
                    final c = await pickCategory(context, cats, widget.kind, selectedId: r.categoryId);
                    if (c != null) setState(() => r.categoryId = c.id);
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: r.amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(isDense: true, labelText: s.amount),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: _rows.length <= 2 ? null : () => setState(() => _rows.removeAt(i).amount.dispose()),
              ),
            ]),
          ),
        Row(children: [
          TextButton.icon(
            icon: const Icon(Icons.add),
            label: Text(s.addPart),
            onPressed: () => setState(() => _rows.add(_SplitRow(null, remaining > 0 ? remaining : null, widget.currency))),
          ),
          const Spacer(),
          FilledButton(
            onPressed: valid
                ? () => Navigator.pop(context, [
                      for (final r in _rows) (categoryId: r.categoryId!, amountMinor: Money.parse(r.amount.text, widget.currency)!),
                    ])
                : null,
            child: Text(s.split),
          ),
        ]),
      ]),
    );
  }
}
