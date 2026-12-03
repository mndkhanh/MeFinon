import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';

/// Recurring transactions (F-LED-7): detected suggestions and manual rules. Auto-posting is daily.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final cats = ref.watch(categoryMapProvider);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Scaffold(
      appBar: AppBar(title: Text(s.recurring)),
      floatingActionButton: FloatingActionButton(tooltip: s.addRecurring, onPressed: () => _edit(context, null), child: const Icon(Icons.add)),
      body: AsyncView(
        value: ref.watch(recurringRulesProvider),
        data: (rules) {
          if (rules.isEmpty) return EmptyState(icon: Icons.autorenew, title: s.noRecurring, message: s.noRecurringHint);
          final suggested = rules.where((r) => r.source == 'detected' && !r.active).toList();
          final active = rules.where((r) => !(r.source == 'detected' && !r.active)).toList();
          final monthly = active.where((r) => r.active && r.type == TxType.expense).fold<int>(0, (a, r) => a + switch (r.cadence) {
                Cadence.weekly => r.amountMinor * 52 ~/ 12,
                Cadence.monthly => r.amountMinor,
                Cadence.yearly => r.amountMinor ~/ 12,
              });
          Widget tile(RecurringRule r) => ListTile(
                leading: CategoryAvatar(category: cats[r.categoryId], fallbackIcon: Icons.autorenew),
                title: Text(r.merchant),
                subtitle: Text('${s.cadenceLabel(r.cadence)} · ${s.nextOn(Dates.date(r.nextExpectedAt, locale))}${r.autoCreate ? ' · ${s.autoPost}' : ''}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  AmountText(r.amountMinor, r.currency),
                  if (r.source == 'detected' && !r.active)
                    IconButton(tooltip: s.track, icon: const Icon(Icons.add_task), onPressed: () => _edit(context, r, activate: true)),
                ]),
                onTap: () => _edit(context, r),
              );
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            if (active.isNotEmpty)
              Card(
                margin: const EdgeInsets.all(16),
                child: ListTile(title: Text(s.recurringMonthlyTotal), trailing: AmountText(monthly, ref.watch(baseCurrencyProvider), style: const TextStyle(fontWeight: FontWeight.w700))),
              ),
            for (final r in active) tile(r),
            if (suggested.isNotEmpty) ...[SectionHeader(s.detectedSubscriptions), for (final r in suggested) tile(r)],
          ]);
        },
      ),
    );
  }

  void _edit(BuildContext context, RecurringRule? r, {bool activate = false}) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _RecurringEditor(rule: r, activate: activate),
      );
}

class _RecurringEditor extends ConsumerStatefulWidget {
  const _RecurringEditor({this.rule, this.activate = false});
  final RecurringRule? rule;
  final bool activate;

  @override
  ConsumerState<_RecurringEditor> createState() => _RecurringEditorState();
}

class _RecurringEditorState extends ConsumerState<_RecurringEditor> {
  late final _merchant = TextEditingController(text: widget.rule?.merchant ?? '');
  late final _amount = TextEditingController(text: widget.rule == null ? '' : Money.toInput(widget.rule!.amountMinor, widget.rule!.currency));
  late Cadence _cadence = widget.rule?.cadence ?? Cadence.monthly;
  late DateTime _next = widget.rule?.nextExpectedAt ?? DateTime.now().add(const Duration(days: 30));
  late TxType _type = widget.rule?.type ?? TxType.expense;
  late String? _categoryId = widget.rule?.categoryId;
  late String? _accountId = widget.rule?.accountId;
  late bool _active = widget.activate || (widget.rule?.active ?? true);
  late bool _autoCreate = widget.rule?.autoCreate ?? false;

  @override
  void dispose() {
    _merchant.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final base = ref.watch(baseCurrencyProvider);
    final cats = ref.watch(categoriesProvider).value ?? const <Category>[];
    final catMap = ref.watch(categoryMapProvider);
    final accounts = ref.watch(activeAccountsProvider);
    final locale = Localizations.localeOf(context).toLanguageTag();
    _accountId ??= accounts.where((a) => a.type.isOwn).firstOrNull?.id ?? accounts.firstOrNull?.id;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.rule == null ? s.addRecurring : s.editRecurring, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          SegmentedButton<TxType>(
            segments: [ButtonSegment(value: TxType.expense, label: Text(s.expense)), ButtonSegment(value: TxType.income, label: Text(s.incomeType))],
            selected: {_type},
            onSelectionChanged: (v) => setState(() {
              _type = v.first;
              _categoryId = null;
            }),
          ),
          const SizedBox(height: 12),
          TextField(controller: _merchant, decoration: InputDecoration(labelText: s.merchant, border: const OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: s.amount, border: const OutlineInputBorder(), helperText: s.amountHelper),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<Cadence>(
            isExpanded: true,
            initialValue: _cadence,
            decoration: InputDecoration(labelText: s.repeats, border: const OutlineInputBorder()),
            items: [for (final c in Cadence.values) DropdownMenuItem(value: c, child: Text(s.cadenceLabel(c)))],
            onChanged: (v) => setState(() => _cadence = v ?? _cadence),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.event),
            label: Text(s.nextOn(Dates.date(_next, locale))),
            onPressed: () async {
              final d = await showDatePicker(context: context, initialDate: _next, firstDate: DateTime(2000), lastDate: DateTime(2100));
              if (d != null) setState(() => _next = DateTime(d.year, d.month, d.day, 9));
            },
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: CategoryAvatar(category: catMap[_categoryId], size: 22),
            label: Text(catMap[_categoryId]?.name ?? s.chooseCategory),
            onPressed: () async {
              final c = await pickCategory(context, cats, _type == TxType.income ? CategoryKind.income : CategoryKind.expense, selectedId: _categoryId);
              if (c != null) setState(() => _categoryId = c.id);
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: accounts.any((a) => a.id == _accountId) ? _accountId : null,
            decoration: InputDecoration(labelText: s.account, border: const OutlineInputBorder()),
            items: [for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name))],
            onChanged: (v) => setState(() => _accountId = v),
          ),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(s.active), value: _active, onChanged: (v) => setState(() => _active = v)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(s.autoPost),
            subtitle: Text(s.autoPostHint),
            value: _autoCreate,
            onChanged: (v) => setState(() => _autoCreate = v),
          ),
          const SizedBox(height: 12),
          Row(children: [
            if (widget.rule != null)
              TextButton(
                onPressed: () async {
                  await ref.read(repoProvider).deleteRecurringRule(widget.rule!.id);
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(s.delete),
              ),
            const Spacer(),
            FilledButton(
              onPressed: () async {
                final minor = Money.parse(_amount.text, widget.rule?.currency ?? base);
                if (_merchant.text.trim().isEmpty) return showSnack(context, s.nameRequired);
                if (minor == null || minor <= 0) return showSnack(context, s.invalidAmount);
                if (_autoCreate && _accountId == null) return showSnack(context, s.errorAccountRequired);
                await ref.read(repoProvider).saveRecurringRule(RecurringRule(
                      id: widget.rule?.id ?? '',
                      merchant: _merchant.text.trim(),
                      amountMinor: minor,
                      currency: widget.rule?.currency ?? base,
                      type: _type,
                      cadence: _cadence,
                      nextExpectedAt: _next,
                      categoryId: _categoryId,
                      accountId: _accountId,
                      active: _active,
                      autoCreate: _autoCreate,
                      source: widget.rule?.source == 'detected' && _active ? 'manual' : (widget.rule?.source ?? 'manual'),
                    ));
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(s.save),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Learned merchant → category rules (F-AI-1). They override the AI's guess.
class MerchantRulesScreen extends ConsumerWidget {
  const MerchantRulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final cats = ref.watch(categoryMapProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.merchantRules)),
      body: AsyncView(
        value: ref.watch(merchantRulesProvider),
        data: (rules) {
          if (rules.isEmpty) return EmptyState(icon: Icons.rule, title: s.noRules, message: s.noRulesHint);
          final sorted = [...rules]..sort((a, b) => b.hits.compareTo(a.hits));
          return ListView(children: [
            Padding(padding: const EdgeInsets.all(16), child: Text(s.rulesExplainer)),
            for (final r in sorted)
              ListTile(
                leading: CategoryAvatar(category: cats[r.categoryId], size: 36),
                title: Text(r.merchant ?? r.merchantNormalized),
                subtitle: Text('→ ${cats[r.categoryId]?.name ?? s.unknownCategory} · ${s.usedTimes(r.hits)}'),
                trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => ref.read(repoProvider).deleteMerchantRule(r.merchantNormalized)),
              ),
          ]);
        },
      ),
    );
  }
}
