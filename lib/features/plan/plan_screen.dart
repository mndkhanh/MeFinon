import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/defaults.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';
import '../dashboard/dashboard_screen.dart' show BudgetBar;

/// Budgets (F-PLN-1) and savings goals (F-PLN-3).
class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.plan),
          bottom: TabBar(tabs: [Tab(text: s.budgets), Tab(text: s.goals)]),
        ),
        body: const TabBarView(children: [_BudgetsTab(), _GoalsTab()]),
      ),
    );
  }
}

class _BudgetsTab extends ConsumerWidget {
  const _BudgetsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final month = ref.watch(selectedMonthProvider);
    final base = ref.watch(baseCurrencyProvider);
    final cats = ref.watch(categoryMapProvider);
    final stats = ref.watch(statsWindowProvider(month)).value;
    final current = stats?.last;
    return AsyncView(
      value: ref.watch(budgetsProvider),
      data: (budgets) {
        final totalBudget = budgets.fold<int>(0, (a, b) => a + b.amountMinor);
        final totalSpent = budgets.fold<int>(0, (a, b) => a + (current?.byCategory[b.categoryId] ?? 0));
        final daysLeft = month == Dates.monthKey(DateTime.now()) ? Dates.daysInMonth(month) - DateTime.now().day + 1 : 0;
        final remaining = totalBudget - totalSpent;
        return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          const Center(child: MonthSwitcher()),
          if (budgets.isNotEmpty)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(s.totalBudget)),
                    Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(children: [
                          AmountText(totalSpent, base, style: const TextStyle(fontWeight: FontWeight.w600)),
                          const Text(' / '),
                          AmountText(totalBudget, base),
                        ]),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: totalBudget == 0 ? 0 : (totalSpent / totalBudget).clamp(0, 1).toDouble(), minHeight: 8),
                  if (daysLeft > 0 && remaining > 0) ...[
                    const SizedBox(height: 8),
                    Text(s.perDayLeft(Money.format(remaining ~/ daysLeft, base), daysLeft), style: Theme.of(context).textTheme.bodySmall),
                  ],
                ]),
              ),
            ),
          if (budgets.isEmpty)
            EmptyState(icon: Icons.pie_chart_outline, title: s.noBudgets, message: s.noBudgetsHint)
          else
            for (final b in budgets)
              BudgetBar(
                category: cats[b.categoryId],
                budget: b,
                spentMinor: current?.byCategory[b.categoryId] ?? 0,
                onTap: () => _editBudget(context, ref, b),
              ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton.icon(onPressed: () => _editBudget(context, ref, null), icon: const Icon(Icons.add), label: Text(s.addBudget)),
          ),
          if (stats != null && budgets.isEmpty == false)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(s.budgetAlertsInfo, style: Theme.of(context).textTheme.bodySmall),
            ),
        ]);
      },
    );
  }

  Future<void> _editBudget(BuildContext context, WidgetRef ref, Budget? b) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _BudgetEditor(budget: b),
      );
}

class _BudgetEditor extends ConsumerStatefulWidget {
  const _BudgetEditor({this.budget});
  final Budget? budget;

  @override
  ConsumerState<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends ConsumerState<_BudgetEditor> {
  late String? _categoryId = widget.budget?.categoryId;
  late final _amount = TextEditingController(
    text: widget.budget == null ? '' : Money.toInput(widget.budget!.amountMinor, widget.budget!.currency),
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// Average spending of the last 3 full months for the category: a sensible starting budget.
  int? _suggestion() {
    if (_categoryId == null) return null;
    final month = Dates.monthKey(DateTime.now());
    final window = ref.read(statsWindowProvider(month)).value;
    if (window == null) return null;
    final prev = window.sublist(window.length - 4, window.length - 1).map((m) => m.byCategory[_categoryId] ?? 0).where((v) => v > 0).toList();
    if (prev.isEmpty) return null;
    return prev.reduce((a, b) => a + b) ~/ prev.length;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final base = ref.watch(baseCurrencyProvider);
    final cats = ref.watch(categoriesProvider).value ?? const <Category>[];
    final catMap = ref.watch(categoryMapProvider);
    final existing = (ref.watch(budgetsProvider).value ?? const <Budget>[]).map((b) => b.categoryId).toSet();
    final suggestion = _suggestion();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.budget == null ? s.addBudget : s.editBudget, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          icon: CategoryAvatar(category: catMap[_categoryId], size: 24),
          label: Text(catMap[_categoryId]?.name ?? s.chooseCategory),
          onPressed: widget.budget != null
              ? null
              : () async {
                  final c = await pickCategory(context, cats.where((c) => !existing.contains(c.id)).toList(), CategoryKind.expense);
                  if (c != null) setState(() => _categoryId = c.id);
                },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: s.monthlyLimit, border: const OutlineInputBorder(), helperText: s.amountHelper),
        ),
        if (suggestion != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _amount.text = Money.toInput(suggestion, base)),
              child: Text(s.suggestedBudget(Money.format(suggestion, base))),
            ),
          ),
        const SizedBox(height: 16),
        Row(children: [
          if (widget.budget != null)
            TextButton(
              onPressed: () async {
                await ref.read(repoProvider).deleteBudget(widget.budget!.id);
                if (context.mounted) Navigator.pop(context);
              },
              child: Text(s.delete),
            ),
          const Spacer(),
          FilledButton(
            onPressed: () async {
              final minor = Money.parse(_amount.text, base);
              if (_categoryId == null) return showSnack(context, s.chooseCategory);
              if (minor == null || minor <= 0) return showSnack(context, s.invalidAmount);
              await ref.read(repoProvider).saveBudget(Budget(id: _categoryId!, categoryId: _categoryId!, amountMinor: minor, currency: base));
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(s.save),
          ),
        ]),
      ]),
    );
  }
}

class _GoalsTab extends ConsumerWidget {
  const _GoalsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final base = ref.watch(baseCurrencyProvider);
    final accounts = ref.watch(accountMapProvider);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return AsyncView(
      value: ref.watch(goalsProvider),
      data: (goals) => ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        if (goals.isEmpty) EmptyState(icon: Icons.flag_outlined, title: s.noGoals, message: s.noGoalsHint),
        for (final g in goals)
          Builder(builder: (context) {
            final saved = g.accountId != null ? (accounts[g.accountId]?.balance ?? 0) : g.savedMinor;
            final ratio = g.targetMinor == 0 ? 0.0 : (saved / g.targetMinor).clamp(0, 1).toDouble();
            final monthsLeft = g.targetDate == null
                ? null
                : (g.targetDate!.year - DateTime.now().year) * 12 + g.targetDate!.month - DateTime.now().month;
            final perMonth = monthsLeft == null || monthsLeft <= 0 ? null : ((g.targetMinor - saved) / monthsLeft).ceil();
            return Card(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _editGoal(context, g),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(Icons.flag, color: Color(g.color)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(g.name, style: Theme.of(context).textTheme.titleMedium)),
                      Text('${(ratio * 100).round()}%', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(value: ratio, minHeight: 10, color: Color(g.color), borderRadius: BorderRadius.circular(5)),
                    const SizedBox(height: 8),
                    Row(children: [AmountText(saved, base), const Text(' / '), AmountText(g.targetMinor, base)]),
                    if (g.targetDate != null) Text(s.goalBy(Dates.date(g.targetDate!, locale)), style: Theme.of(context).textTheme.bodySmall),
                    if (perMonth != null && perMonth > 0) Text(s.goalPerMonth(Money.format(perMonth, base)), style: Theme.of(context).textTheme.bodySmall),
                    if (g.accountId != null) Text(s.goalLinked(accounts[g.accountId]?.name ?? '?'), style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
              ),
            );
          }),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OutlinedButton.icon(onPressed: () => _editGoal(context, null), icon: const Icon(Icons.add), label: Text(s.addGoal)),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => context.push('/insights/ask?q=${Uri.encodeComponent(s.whatIfPrompt)}'),
              icon: const Icon(Icons.auto_awesome),
              label: Text(s.askWhatIf),
            ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _editGoal(BuildContext context, Goal? g) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _GoalEditor(goal: g),
      );
}

class _GoalEditor extends ConsumerStatefulWidget {
  const _GoalEditor({this.goal});
  final Goal? goal;

  @override
  ConsumerState<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends ConsumerState<_GoalEditor> {
  late final _name = TextEditingController(text: widget.goal?.name ?? '');
  late final _target = TextEditingController(text: widget.goal == null ? '' : Money.toInput(widget.goal!.targetMinor, ref.read(baseCurrencyProvider)));
  late final _saved = TextEditingController(text: widget.goal == null ? '' : Money.toInput(widget.goal!.savedMinor, ref.read(baseCurrencyProvider)));
  late DateTime? _date = widget.goal?.targetDate;
  late String? _accountId = widget.goal?.accountId;
  late int _color = widget.goal?.color ?? paletteColors[2];

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _saved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final base = ref.watch(baseCurrencyProvider);
    final accounts = ref.watch(activeAccountsProvider);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.goal == null ? s.addGoal : s.editGoal, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(controller: _name, decoration: InputDecoration(labelText: s.name, border: const OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(
            controller: _target,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: s.targetAmount, border: const OutlineInputBorder(), helperText: s.amountHelper),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: _accountId,
            decoration: InputDecoration(labelText: s.linkAccount, border: const OutlineInputBorder(), helperText: s.linkAccountHelper),
            items: [DropdownMenuItem(value: null, child: Text(s.none)), for (final a in accounts) DropdownMenuItem(value: a.id, child: Text(a.name))],
            onChanged: (v) => setState(() => _accountId = v),
          ),
          if (_accountId == null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _saved,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: s.savedSoFar, border: const OutlineInputBorder()),
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.event),
            label: Text(_date == null ? s.targetDateOptional : Dates.date(_date!, locale)),
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _date ?? DateTime.now().add(const Duration(days: 365)),
                firstDate: DateTime.now(),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _date = d);
            },
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final c in paletteColors.take(8))
              GestureDetector(
                onTap: () => setState(() => _color = c),
                child: CircleAvatar(radius: 14, backgroundColor: Color(c), child: _color == c ? const Icon(Icons.check, size: 16, color: Colors.white) : null),
              ),
          ]),
          const SizedBox(height: 20),
          Row(children: [
            if (widget.goal != null)
              TextButton(
                onPressed: () async {
                  await ref.read(repoProvider).deleteGoal(widget.goal!.id);
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(s.delete),
              ),
            const Spacer(),
            FilledButton(
              onPressed: () async {
                final target = Money.parse(_target.text, base);
                final saved = _saved.text.trim().isEmpty ? 0 : Money.parse(_saved.text, base);
                if (_name.text.trim().isEmpty) return showSnack(context, s.nameRequired);
                if (target == null || target <= 0 || saved == null) return showSnack(context, s.invalidAmount);
                await ref.read(repoProvider).saveGoal(Goal(
                      id: widget.goal?.id ?? '',
                      name: _name.text.trim(),
                      targetMinor: target,
                      savedMinor: saved,
                      targetDate: _date,
                      accountId: _accountId,
                      color: _color,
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
