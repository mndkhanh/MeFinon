import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';

class TransactionTile extends ConsumerWidget {
  const TransactionTile({super.key, required this.txn, this.onTap, this.selected = false, this.onLongPress});
  final Txn txn;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final cats = ref.watch(categoryMapProvider);
    final accounts = ref.watch(accountMapProvider);
    final cat = txn.categoryId == null ? null : cats[txn.categoryId];
    final account = accounts[txn.accountId];
    final isTransfer = txn.type == TxType.transfer;
    final title = isTransfer
        ? s.transferTo(accounts[txn.toAccountId]?.name ?? '?')
        : (txn.merchant?.isNotEmpty ?? false)
            ? txn.merchant!
            : (cat?.name ?? s.uncategorized);
    final subtitle = [
      if (!isTransfer && (txn.merchant?.isNotEmpty ?? false)) cat?.name ?? s.uncategorized,
      account?.name ?? '',
      if (txn.note?.isNotEmpty ?? false) txn.note!,
    ].where((e) => e.isNotEmpty).join(' · ');
    final signed = switch (txn.type) {
      TxType.expense => -txn.amountMinor,
      TxType.income => txn.amountMinor,
      TxType.transfer => txn.amountMinor,
    };

    return ListTile(
      selected: selected,
      onTap: onTap ?? () => context.push('/transactions/${txn.id}'),
      onLongPress: onLongPress,
      leading: selected
          ? const CircleAvatar(child: Icon(Icons.check))
          : isTransfer
              ? CircleAvatar(backgroundColor: Theme.of(context).colorScheme.secondaryContainer, child: const Icon(Icons.swap_horiz))
              : CategoryAvatar(category: cat),
      title: Row(children: [
        Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
        if (txn.source == TxSource.receipt || txn.source == TxSource.screenshot)
          const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.receipt, size: 14)),
        if (txn.source == TxSource.recurring) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.autorenew, size: 14)),
        if (txn.splitGroupId != null) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.call_split, size: 14)),
      ]),
      subtitle: subtitle.isEmpty ? null : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: AmountText(
        signed,
        txn.currency,
        signed: !isTransfer,
        colored: !isTransfer,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}
