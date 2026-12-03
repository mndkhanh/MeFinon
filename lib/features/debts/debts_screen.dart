import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';
import '../accounts/accounts_screen.dart' show accountTxProvider;
import '../transactions/transaction_tile.dart';

/// Debts with people. Each person is an account of type `person`: lending or paying back moves
/// money from your account to theirs (balance > 0: they owe you), borrowing or being repaid moves
/// it back. Balances, net worth and history therefore come from the normal ledger.
final peopleProvider = Provider<List<Account>>(
  (ref) => (ref.watch(accountsProvider).value ?? const <Account>[]).where((a) => a.isPerson && !a.archived).toList(),
);

class DebtsScreen extends ConsumerWidget {
  const DebtsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final base = ref.watch(baseCurrencyProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.debts)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showPersonEditor(context, null),
        icon: const Icon(Icons.person_add_alt),
        label: Text(s.addPerson),
      ),
      body: AsyncView(
        value: ref.watch(accountsProvider),
        data: (all) {
          final people = ref.watch(peopleProvider);
          final archived = all.where((a) => a.isPerson && a.archived).toList()..sort((a, b) => a.name.compareTo(b.name));
          if (people.isEmpty && archived.isEmpty) {
            return EmptyState(icon: Icons.handshake_outlined, title: s.noDebts, message: s.noDebtsHint);
          }
          final open = people.where((p) => p.balance != 0).toList()..sort((a, b) => b.balance.abs().compareTo(a.balance.abs()));
          final done = people.where((p) => p.balance == 0).toList()..sort((a, b) => a.name.compareTo(b.name));
          final totals = debtTotals(people, base);
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            DebtTotalsCard(owedToMe: totals.owedToMe, iOwe: totals.iOwe, currency: base),
            for (final p in open) PersonTile(person: p),
            if (done.isNotEmpty) ...[
              SectionHeader(s.settledPeople),
              for (final p in done) PersonTile(person: p),
            ],
            // Kept reachable so a person can be opened and unarchived.
            if (archived.isNotEmpty) ...[
              SectionHeader(s.archived),
              for (final p in archived) PersonTile(person: p),
            ],
          ]);
        },
      ),
    );
  }
}

class DebtTotalsCard extends StatelessWidget {
  const DebtTotalsCard({super.key, required this.owedToMe, required this.iOwe, required this.currency, this.onTap, this.margin});
  final int owedToMe;
  final int iOwe;
  final String currency;
  final VoidCallback? onTap;
  final EdgeInsets? margin;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context);
    Widget cell(String label, int v, Color color) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.textTheme.labelMedium),
            const SizedBox(height: 2),
            AmountText(v, currency, style: t.textTheme.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w700)),
          ]),
        );
    return Card(
      margin: margin ?? const EdgeInsets.all(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            cell(s.owedToMe, owedToMe, incomeColor),
            cell(s.iOwe, iOwe, expenseColor),
            if (onTap != null) const Icon(Icons.chevron_right),
          ]),
        ),
      ),
    );
  }
}

bool _overdue(Account p) => p.dueAt != null && p.balance != 0 && p.dueAt!.isBefore(Dates.dayOnly(DateTime.now()));

class PersonTile extends ConsumerWidget {
  const PersonTile({super.key, required this.person});
  final Account person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final b = person.balance;
    final status = b > 0 ? s.owesYou : b < 0 ? s.youOwe : s.settled;
    final overdue = _overdue(person);
    return ListTile(
      leading: CircleAvatar(child: Text(person.name.isEmpty ? '?' : person.name.characters.first.toUpperCase())),
      title: Text(person.name),
      subtitle: Text(
        [status, if (person.dueAt != null && b != 0) (overdue ? s.overdue : s.dueOn(Dates.date(person.dueAt!, locale)))].join(' · '),
        style: overdue ? const TextStyle(color: expenseColor, fontWeight: FontWeight.w600) : null,
      ),
      trailing: AmountText(b.abs(), person.currency,
          style: TextStyle(fontWeight: FontWeight.w700, color: b > 0 ? incomeColor : b < 0 ? expenseColor : null)),
      onTap: () => context.push('/more/debts/${person.id}'),
    );
  }
}

class DebtDetailScreen extends ConsumerWidget {
  const DebtDetailScreen({super.key, required this.personId});
  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final t = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final person = ref.watch(accountMapProvider)[personId];
    if (person == null) return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.person_off_outlined, title: s.accountNotFound));
    final b = person.balance;
    final overdue = _overdue(person);
    return Scaffold(
      appBar: AppBar(title: Text(person.name), actions: [
        IconButton(tooltip: s.edit, icon: const Icon(Icons.edit_outlined), onPressed: () => showPersonEditor(context, person)),
      ]),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            Text(b > 0 ? '${person.name} ${s.owesYou}' : b < 0 ? '${s.iOwe} ${person.name}' : s.settled),
            const SizedBox(height: 4),
            AmountText(b.abs(), person.currency,
                style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, color: b > 0 ? incomeColor : b < 0 ? expenseColor : null)),
            if (person.dueAt != null && b != 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Chip(
                  avatar: Icon(Icons.event, size: 18, color: overdue ? expenseColor : null),
                  label: Text(overdue ? '${s.overdue} · ${Dates.date(person.dueAt!, locale)}' : s.dueOn(Dates.date(person.dueAt!, locale))),
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => showDebtMove(context, person, gave: true),
                icon: const Icon(Icons.call_made),
                label: Text(s.iGave),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => showDebtMove(context, person, gave: false),
                icon: const Icon(Icons.call_received),
                label: Text(s.iReceived),
              ),
            ),
          ]),
        ),
        if (b != 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            // They owe you -> you receive; you owe -> you give. Pre-filled with the full balance.
            child: OutlinedButton.icon(
              onPressed: () => showDebtMove(context, person, gave: b < 0, amountMinor: b.abs()),
              icon: const Icon(Icons.done_all),
              label: Text(s.settleUp),
            ),
          ),
        SectionHeader(s.debtHistory),
        AsyncView(
          value: ref.watch(accountTxProvider(personId)),
          data: (list) => list.isEmpty
              ? EmptyState(icon: Icons.receipt_long_outlined, title: s.noTransactionsYet)
              : Column(children: [for (final tx in list) TransactionTile(txn: tx)]),
        ),
      ]),
    );
  }
}

// ---------- Record money given / received ----------

Future<void> showDebtMove(BuildContext context, Account person, {required bool gave, int? amountMinor}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DebtMoveSheet(person: person, gave: gave, amountMinor: amountMinor),
    );

class _DebtMoveSheet extends ConsumerStatefulWidget {
  const _DebtMoveSheet({required this.person, required this.gave, this.amountMinor});
  final Account person;
  final bool gave;
  final int? amountMinor;

  @override
  ConsumerState<_DebtMoveSheet> createState() => _DebtMoveSheetState();
}

class _DebtMoveSheetState extends ConsumerState<_DebtMoveSheet> {
  late final _amount = TextEditingController(text: widget.amountMinor == null ? '' : Money.toInput(widget.amountMinor!, widget.person.currency));
  final _note = TextEditingController();
  String? _accountId;
  DateTime _date = DateTime.now();
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  List<Account> _own() => ref.read(activeAccountsProvider).where((a) => a.type.isOwn && a.currency == widget.person.currency).toList();

  Future<void> _save() async {
    final s = S.of(context);
    final minor = Money.parse(_amount.text.trim(), widget.person.currency);
    if (minor == null || minor <= 0) return showSnack(context, s.errorAmountRequired);
    final account = _accountId ?? _own().firstOrNull?.id;
    if (account == null) return showSnack(context, s.errorAccountRequired);
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).recordDebtMove(
            person: widget.person,
            ownAccountId: account,
            gave: widget.gave,
            amountMinor: minor,
            occurredAt: _date,
            note: _note.text,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final own = ref.watch(activeAccountsProvider).where((a) => a.type.isOwn && a.currency == widget.person.currency).toList();
    _accountId ??= own.firstOrNull?.id;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${widget.gave ? s.iGave : s.iReceived} · ${widget.person.name}', style: Theme.of(context).textTheme.titleLarge),
          Text(widget.gave ? s.iGaveHint : s.iReceivedHint, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: widget.amountMinor == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: s.amount, suffixText: widget.person.currency, border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: own.any((a) => a.id == _accountId) ? _accountId : null,
            decoration: InputDecoration(labelText: s.myAccount, border: const OutlineInputBorder()),
            items: [for (final a in own) DropdownMenuItem(value: a.id, child: Text(a.name))],
            onChanged: (v) => setState(() => _accountId = v),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime.now().add(const Duration(days: 1)));
              if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute));
            },
            child: InputDecorator(
              decoration: InputDecoration(labelText: s.date, border: const OutlineInputBorder(), prefixIcon: const Icon(Icons.event_outlined)),
              child: Text(Dates.date(_date, locale)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(controller: _note, maxLength: 1000, decoration: InputDecoration(labelText: s.note, border: const OutlineInputBorder())),
          const SizedBox(height: 8),
          FilledButton(onPressed: _busy ? null : _save, child: Text(s.save)),
        ]),
      ),
    );
  }
}

// ---------- Add / edit a person ----------

Future<void> showPersonEditor(BuildContext context, Account? person) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PersonEditor(person: person),
    );

class _PersonEditor extends ConsumerStatefulWidget {
  const _PersonEditor({this.person});
  final Account? person;

  @override
  ConsumerState<_PersonEditor> createState() => _PersonEditorState();
}

class _PersonEditorState extends ConsumerState<_PersonEditor> {
  late final _name = TextEditingController(text: widget.person?.name ?? '');
  late final _opening = TextEditingController(
    text: widget.person == null || widget.person!.openingBalanceMinor == 0 ? '' : Money.toInput(widget.person!.openingBalanceMinor.abs(), widget.person!.currency),
  );
  late bool _theyOwe = (widget.person?.openingBalanceMinor ?? 0) >= 0;
  late DateTime? _due = widget.person?.dueAt;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = S.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) return showSnack(context, s.nameRequired);
    final String currency = widget.person == null ? ref.read(baseCurrencyProvider) : widget.person!.currency;
    final raw = _opening.text.trim();
    final minor = raw.isEmpty ? 0 : Money.parse(raw, currency);
    if (minor == null) return showSnack(context, s.invalidAmount);
    final opening = _theyOwe ? minor.abs() : -minor.abs();
    setState(() => _busy = true);
    try {
      final repo = ref.read(repoProvider);
      final p = widget.person;
      if (p == null) {
        final id = await repo.saveAccount(newPerson(
          name: name,
          currency: currency,
          sortOrder: ref.read(accountsProvider).value?.length ?? 0,
          openingBalanceMinor: opening,
          dueAt: _due,
        ));
        if (mounted) {
          Navigator.pop(context);
          GoRouter.of(context).push('/more/debts/$id');
        }
      } else {
        await repo.saveAccount(p.copyWith(name: name, openingBalanceMinor: opening, dueAt: _due, clearDueAt: _due == null));
        if (mounted) Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archiveOrDelete() async {
    final s = S.of(context);
    final p = widget.person!;
    final repo = ref.read(repoProvider);
    final used = await repo.accountHasTransactions(p.id);
    if (!mounted) return;
    if (used) {
      await repo.saveAccount(p.copyWith(archived: !p.archived));
      if (mounted) {
        Navigator.pop(context);
        showSnack(context, p.archived ? s.unarchived : s.archivedHint);
      }
    } else if (await confirmDialog(context, title: s.deleteAccountTitle(p.name), destructive: true, confirmLabel: s.delete)) {
      await repo.deleteAccount(p.id);
      if (mounted) {
        Navigator.pop(context);
        GoRouter.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final editing = widget.person != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(editing ? s.editPerson : s.addPerson, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            maxLength: 60,
            autofocus: !editing,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: s.name, border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 4),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(s.theyOweMe)),
              ButtonSegment(value: false, label: Text(s.iOweThem)),
            ],
            selected: {_theyOwe},
            onSelectionChanged: (v) => setState(() => _theyOwe = v.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _opening,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: s.existingDebt, border: const OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          InputDecorator(
            decoration: InputDecoration(labelText: s.dueDate, border: const OutlineInputBorder(), contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 4)),
            child: Row(children: [
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                  onPressed: () async {
                    final now = DateTime.now();
                    final d = await showDatePicker(context: context, initialDate: _due ?? now.add(const Duration(days: 30)), firstDate: DateTime(2000), lastDate: DateTime(now.year + 20));
                    if (d != null) setState(() => _due = DateTime(d.year, d.month, d.day, 12));
                  },
                  child: Text(_due == null ? s.noDueDate : Dates.date(_due!, locale)),
                ),
              ),
              if (_due != null) IconButton(tooltip: s.delete, icon: const Icon(Icons.clear), onPressed: () => setState(() => _due = null)),
            ]),
          ),
          const SizedBox(height: 20),
          Row(children: [
            if (editing)
              TextButton(onPressed: _busy ? null : _archiveOrDelete, child: Text(widget.person!.archived ? s.unarchive : s.archiveOrDelete)),
            const Spacer(),
            FilledButton(onPressed: _busy ? null : _save, child: Text(s.save)),
          ]),
        ]),
      ),
    );
  }
}
