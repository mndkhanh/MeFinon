import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';
import 'tx_form.dart';

final _receiptUrlProvider = FutureProvider.family<String?, String>((ref, receiptId) async {
  final path = await ref.watch(repoProvider).receiptStoragePath(receiptId);
  if (path == null) return null;
  return ref.watch(aiServiceProvider).imageUrl(path);
});

/// Transaction detail (spec §9.4): fields, receipt image, line items, AI metadata.
class TransactionDetailScreen extends ConsumerWidget {
  const TransactionDetailScreen({super.key, required this.transactionId});
  final String transactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return AsyncView(
      value: ref.watch(transactionProvider(transactionId)),
      data: (t) {
        if (t == null) {
          return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.delete_outline, title: s.transactionNotFound));
        }
        final cats = ref.watch(categoryMapProvider);
        final accounts = ref.watch(accountMapProvider);
        final base = ref.watch(baseCurrencyProvider);
        final cat = cats[t.categoryId];
        final signed = t.type == TxType.expense ? -t.amountMinor : t.amountMinor;
        Widget row(IconData icon, String label, Widget value) => ListTile(leading: Icon(icon), title: Text(label), subtitle: value);

        return Scaffold(
          appBar: AppBar(
            actions: [
              IconButton(tooltip: s.edit, icon: const Icon(Icons.edit_outlined), onPressed: () => context.push('/edit?id=${t.id}')),
              IconButton(
                tooltip: s.duplicate,
                icon: const Icon(Icons.copy_outlined),
                onPressed: () async {
                  final copy = TxFormData.fromTxn(t)
                    ..id = ''
                    ..occurredAt = DateTime.now()
                    ..source = TxSource.manual
                    ..receiptId = null
                    ..splitGroupId = null
                    ..recurringRuleId = null
                    ..ai = null;
                  await ref.read(repoProvider).saveTransaction(copy.toTxn(base), learnCategory: false);
                  if (context.mounted) showSnack(context, s.duplicated);
                },
              ),
              IconButton(
                tooltip: s.delete,
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (!await confirmDialog(context, title: s.deleteTransactionsTitle(1), destructive: true, confirmLabel: s.delete)) return;
                  await ref.read(repoProvider).deleteTransaction(t.id);
                  if (context.mounted) context.pop();
                },
              ),
            ],
          ),
          body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            const SizedBox(height: 8),
            Center(child: t.type == TxType.transfer ? const CircleAvatar(radius: 32, child: Icon(Icons.swap_horiz, size: 32)) : CategoryAvatar(category: cat, size: 64)),
            const SizedBox(height: 12),
            Center(
              child: AmountText(signed, t.currency,
                  signed: t.type != TxType.transfer,
                  colored: t.type != TxType.transfer,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            if (t.currency != base) Center(child: Text('≈ ${Money.format(t.amountBaseMinor, base)}  (1 ${t.currency} = ${t.fxRateToBase ?? '?'} $base)')),
            const SizedBox(height: 8),
            Center(child: Text(t.merchant ?? (t.type == TxType.transfer ? s.transfer : cat?.name ?? s.uncategorized), style: Theme.of(context).textTheme.titleMedium)),
            const Divider(height: 32),
            row(Icons.event_outlined, s.dateTime, Text(Dates.dateTime(t.occurredAt, locale))),
            if (t.type != TxType.transfer) row(Icons.category_outlined, s.category, Text(cat?.name ?? s.uncategorized)),
            row(Icons.account_balance_wallet_outlined, t.type == TxType.transfer ? s.fromAccount : s.account, Text(accounts[t.accountId]?.name ?? '—')),
            if (t.type == TxType.transfer) row(Icons.call_received, s.toAccount, Text(accounts[t.toAccountId]?.name ?? '—')),
            if (t.note != null) row(Icons.notes, s.note, Text(t.note!)),
            if (t.tags.isNotEmpty) row(Icons.tag, s.tags, Wrap(spacing: 6, children: [for (final g in t.tags) Chip(label: Text('#$g'))])),
            if (t.splitGroupId != null) _SplitInfo(groupId: t.splitGroupId!, currentId: t.id),
            if (t.lineItems.isNotEmpty) ...[
              SectionHeader(s.lineItemsCount(t.lineItems.length)),
              for (final li in t.lineItems)
                ListTile(dense: true, title: Text(li.name), subtitle: Text('× ${li.qty}'), trailing: Text(Money.format(li.totalMinor, t.currency))),
              if (t.taxMinor != null) ListTile(dense: true, title: Text(s.tax), trailing: Text(Money.format(t.taxMinor!, t.currency))),
            ],
            if (t.receiptId != null) ...[
              SectionHeader(s.receipt),
              _ReceiptImage(receiptId: t.receiptId!),
            ],
            if (t.ai != null) ...[
              SectionHeader(s.aiDetails),
              ListTile(
                dense: true,
                leading: const Icon(Icons.auto_awesome),
                title: Text('${t.ai!.model} · ${t.ai!.promptVersion}'),
                subtitle: Text([
                  s.confidencePct((t.ai!.confidence * 100).round()),
                  if (t.ai!.correctedFields.isNotEmpty) s.correctedFields(t.ai!.correctedFields.join(', ')),
                ].join('\n')),
              ),
            ],
            ListTile(dense: true, title: Text(s.sourceLabel(t.source.wire))),
          ]),
        );
      },
    );
  }
}

class _SplitInfo extends ConsumerWidget {
  const _SplitInfo({required this.groupId, required this.currentId});
  final String groupId;
  final String currentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final cats = ref.watch(categoryMapProvider);
    return StreamBuilder<List<Txn>>(
      stream: ref.watch(repoProvider).watchSplitGroup(groupId),
      builder: (context, snap) {
        final parts = snap.data ?? const <Txn>[];
        if (parts.length < 2) return const SizedBox.shrink();
        final total = parts.fold<int>(0, (a, t) => a + t.amountMinor);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader(s.splitParts(Money.format(total, parts.first.currency))),
          for (final p in parts)
            ListTile(
              dense: true,
              selected: p.id == currentId,
              leading: CategoryAvatar(category: cats[p.categoryId], size: 28),
              title: Text(cats[p.categoryId]?.name ?? s.uncategorized),
              trailing: Text(Money.format(p.amountMinor, p.currency)),
              onTap: p.id == currentId ? null : () => context.pushReplacement('/transactions/${p.id}'),
            ),
        ]);
      },
    );
  }
}

class _ReceiptImage extends ConsumerWidget {
  const _ReceiptImage({required this.receiptId});
  final String receiptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(_receiptUrlProvider(receiptId));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: url.when(
        data: (u) => u == null
            ? const SizedBox.shrink()
            : GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog.fullscreen(
                    child: Stack(children: [
                      InteractiveViewer(maxScale: 5, child: Center(child: Image.network(u))),
                      Positioned(top: 8, right: 8, child: SafeArea(child: IconButton.filled(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)))),
                    ]),
                  ),
                ),
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(u, height: 280, fit: BoxFit.cover)),
              ),
        loading: () => const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
        error: (e, _) => Text('$e'),
      ),
    );
  }
}
