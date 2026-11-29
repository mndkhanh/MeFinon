import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../data/defaults.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/icons.dart';
import '../../ui/widgets.dart';
import '../transactions/transaction_tile.dart';

/// Accounts with balances (spec §9.5, F-LED-2).
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final base = ref.watch(baseCurrencyProvider);
    return Scaffold(
      appBar: AppBar(title: Text(s.accounts)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAccountEditor(context, ref, null),
        icon: const Icon(Icons.add),
        label: Text(s.addAccount),
      ),
      body: AsyncView(
        value: ref.watch(accountsProvider),
        data: (all) {
          // People (debts) have their own screen; their balances still count in net worth.
          final active = all.where((a) => !a.archived && a.type.isOwn).toList();
          final archived = all.where((a) => a.archived && a.type.isOwn).toList();
          final debts = debtTotals(all, base);
          final liquid = active.where((a) => a.type.isLiquid && a.currency == base).fold<int>(0, (x, a) => x + a.balance);
          final debt = active.where((a) => a.type == AccountType.creditCard && a.currency == base).fold<int>(0, (x, a) => x + a.balance);
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Row(children: [Expanded(child: Text(s.netWorth)), AmountText(ref.watch(netWorthProvider), base, style: const TextStyle(fontWeight: FontWeight.w700))]),
                  const SizedBox(height: 6),
                  Row(children: [Expanded(child: Text(s.liquidMoney)), AmountText(liquid, base)]),
                  const SizedBox(height: 6),
                  Row(children: [Expanded(child: Text(s.cardDebt)), AmountText(debt, base, colored: true)]),
                  if (debts.owedToMe != 0 || debts.iOwe != 0) ...[
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () => context.push('/more/debts'),
                      child: Row(children: [
                        Expanded(child: Text(s.debtsNet)),
                        AmountText(debts.owedToMe - debts.iOwe, base, colored: true),
                        const Icon(Icons.chevron_right, size: 18),
                      ]),
                    ),
                  ],
                ]),
              ),
            ),
            for (final a in active) _AccountTile(account: a),
            if (archived.isNotEmpty) ...[
              SectionHeader(s.archived),
              for (final a in archived) _AccountTile(account: a),
            ],
          ]);
        },
      ),
    );
  }
}

class _AccountTile extends ConsumerWidget {
  const _AccountTile({required this.account});
  final Account account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    return ListTile(
      leading: CircleAvatar(backgroundColor: Color(account.color).withValues(alpha: 0.15), child: Icon(iconFor(account.icon), color: Color(account.color))),
      title: Text(account.name),
      subtitle: Text('${s.accountTypeLabel(account.type)} · ${account.currency}'),
      trailing: AmountText(account.balance, account.currency, colored: account.balance < 0, style: const TextStyle(fontWeight: FontWeight.w600)),
      onTap: () => context.push('/more/accounts/${account.id}'),
    );
  }
}

/// Account history + edit entry point.
class AccountDetailScreen extends ConsumerWidget {
  const AccountDetailScreen({super.key, required this.accountId});
  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final account = ref.watch(accountMapProvider)[accountId];
    if (account == null) return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.account_balance_wallet_outlined, title: s.accountNotFound));
    final txAsync = ref.watch(accountTxProvider(accountId));
    return Scaffold(
      appBar: AppBar(title: Text(account.name), actions: [
        IconButton(tooltip: s.edit, icon: const Icon(Icons.edit_outlined), onPressed: () => showAccountEditor(context, ref, account)),
      ]),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            Text(s.currentBalance),
            AmountText(account.balance, account.currency, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
            if (account.archived) Padding(padding: const EdgeInsets.only(top: 8), child: Chip(label: Text(s.archived))),
          ]),
        ),
        SectionHeader(s.recentTransactions),
        AsyncView(
          value: txAsync,
          data: (list) => list.isEmpty
              ? EmptyState(icon: Icons.receipt_long_outlined, title: s.noTransactionsYet)
              : Column(children: [for (final t in list) TransactionTile(txn: t)]),
        ),
      ]),
    );
  }
}

Stream<List<Txn>> _byField(Ref ref, String field, String accountId) => ref
    .watch(repoProvider)
    .col('transactions')
    .where(field, isEqualTo: accountId)
    .orderBy('occurredAt', descending: true)
    .limit(100)
    .snapshots()
    .map((snap) => snap.docs.map(Txn.fromDoc).toList());

final _outgoingProvider = StreamProvider.family<List<Txn>, String>((ref, id) => _byField(ref, 'accountId', id));
final _incomingProvider = StreamProvider.family<List<Txn>, String>((ref, id) => _byField(ref, 'toAccountId', id));

/// Everything touching the account: its own transactions plus transfers into it.
final accountTxProvider = Provider.family<AsyncValue<List<Txn>>, String>((ref, id) {
  final out = ref.watch(_outgoingProvider(id));
  final inc = ref.watch(_incomingProvider(id));
  if (out.hasError) return AsyncValue.error(out.error!, out.stackTrace ?? StackTrace.current);
  if (inc.hasError) return AsyncValue.error(inc.error!, inc.stackTrace ?? StackTrace.current);
  if (!out.hasValue || !inc.hasValue) return const AsyncValue.loading();
  final all = [...out.value!, ...inc.value!]..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
  return AsyncValue.data(all.take(100).toList());
});

Future<void> showAccountEditor(BuildContext context, WidgetRef ref, Account? account) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AccountEditor(account: account),
    );

class _AccountEditor extends ConsumerStatefulWidget {
  const _AccountEditor({this.account});
  final Account? account;

  @override
  ConsumerState<_AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends ConsumerState<_AccountEditor> {
  late final _name = TextEditingController(text: widget.account?.name ?? '');
  late AccountType _type = widget.account?.type ?? AccountType.bank;
  late String _currency = widget.account?.currency ?? ref.read(baseCurrencyProvider);
  late final _opening = TextEditingController(
    text: widget.account == null ? '' : Money.toInput(widget.account!.openingBalanceMinor, widget.account!.currency),
  );
  late int _color = widget.account?.color ?? paletteColors[2];
  late String _icon = widget.account?.icon ?? 'account_balance';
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
    final raw = _opening.text.trim();
    final neg = raw.startsWith('-');
    final minor = raw.isEmpty ? 0 : Money.parse(raw.replaceFirst('-', ''), _currency);
    if (minor == null) return showSnack(context, s.invalidAmount);
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).saveAccount(Account(
            id: widget.account?.id ?? '',
            name: name,
            type: _type,
            currency: _currency,
            // Credit cards: the balance is what you owe, stored negative (same as onboarding).
            openingBalanceMinor: _type == AccountType.creditCard ? -minor.abs() : (neg ? -minor : minor),
            archived: widget.account?.archived ?? false,
            color: _color,
            icon: _icon,
            sortOrder: widget.account?.sortOrder ?? ref.read(accountsProvider).value?.length ?? 0,
            dueAt: widget.account?.dueAt,
          ));
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archiveOrDelete() async {
    final s = S.of(context);
    final a = widget.account!;
    final repo = ref.read(repoProvider);
    final used = await repo.accountHasTransactions(a.id);
    if (!mounted) return;
    if (used) {
      await repo.saveAccount(a.copyWith(archived: !a.archived));
      if (mounted) {
        Navigator.pop(context);
        showSnack(context, a.archived ? s.unarchived : s.archivedHint);
      }
    } else if (await confirmDialog(context, title: s.deleteAccountTitle(a.name), destructive: true, confirmLabel: s.delete)) {
      await repo.deleteAccount(a.id);
      if (mounted) {
        Navigator.pop(context);
        GoRouter.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final editing = widget.account != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(editing ? s.editAccount : s.addAccount, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(controller: _name, maxLength: 60, autofocus: !editing, decoration: InputDecoration(labelText: s.name, border: const OutlineInputBorder())),
          const SizedBox(height: 12),
          DropdownButtonFormField<AccountType>(
            isExpanded: true,
            initialValue: _type,
            decoration: InputDecoration(labelText: s.type, border: const OutlineInputBorder()),
            items: [
              for (final t in AccountType.values.where((t) => t.isOwn || t == _type)) DropdownMenuItem(value: t, child: Text(s.accountTypeLabel(t))),
            ],
            onChanged: (v) => setState(() {
              _type = v ?? _type;
              _icon = switch (_type) {
                AccountType.cash => 'wallet',
                AccountType.bank => 'account_balance',
                AccountType.creditCard => 'credit_card',
                AccountType.ewallet => 'phone_iphone',
                AccountType.savings => 'savings',
                AccountType.investment => 'trending_up',
                AccountType.person => 'person',
              };
            }),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _opening,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: InputDecoration(labelText: s.openingBalance, helperText: s.openingBalanceHelper, border: const OutlineInputBorder()),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 100,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _currency,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: {...Money.commonCurrencies, _currency}.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: editing ? null : (v) => setState(() => _currency = v ?? _currency),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in paletteColors)
              GestureDetector(
                onTap: () => setState(() => _color = c),
                child: CircleAvatar(radius: 14, backgroundColor: Color(c), child: _color == c ? const Icon(Icons.check, size: 16, color: Colors.white) : null),
              ),
          ]),
          const SizedBox(height: 20),
          Row(children: [
            if (editing)
              TextButton(
                onPressed: _busy ? null : _archiveOrDelete,
                child: Text(widget.account!.archived ? s.unarchive : s.archiveOrDelete),
              ),
            const Spacer(),
            FilledButton(onPressed: _busy ? null : _save, child: Text(s.save)),
          ]),
        ]),
      ),
    );
  }
}
