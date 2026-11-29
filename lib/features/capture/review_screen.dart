import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';
import '../transactions/tx_form.dart';
import 'capture_service.dart';

final _receiptProvider = StreamProvider.family<Map<String, dynamic>?, String>(
  (ref, id) => ref.watch(repoProvider).watchReceipt(id),
);

final _imageUrlProvider = FutureProvider.family<String, String>((ref, path) => ref.watch(aiServiceProvider).imageUrl(path));

/// Review AI-extracted drafts next to the image before anything is saved (F-CAP-3).
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key, required this.receiptId});
  final String receiptId;

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _Item {
  _Item(this.form, this.original, {this.include = true});
  final TxFormData form;
  final Draft? original;
  bool include;
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  List<_Item>? _items;
  List<String> _warnings = const [];
  bool _saving = false;
  bool _manual = false;

  void _init(Map<String, dynamic> receipt) {
    final base = ref.read(baseCurrencyProvider);
    final kind = receipt['kind'] == 'screenshot' ? TxSource.screenshot : TxSource.receipt;
    final ex = receipt['extraction'] is Map ? Extraction.fromMap(Map<String, dynamic>.from(receipt['extraction'] as Map)) : null;
    if (ex == null || ex.drafts.isEmpty) {
      _manual = true;
      _warnings = ex?.warnings ?? const [];
      _items = [_Item(TxFormData(currency: base, source: kind, receiptId: widget.receiptId), null)];
      return;
    }
    _warnings = ex.warnings;
    _items = [
      for (final d in ex.drafts)
        _Item(
          TxFormData.fromDraft(
            d,
            source: kind,
            receiptId: widget.receiptId,
            ai: AiMeta(model: ex.model, promptVersion: ex.promptVersion, confidence: d.confidence),
          ),
          d,
          // Likely duplicates from screenshots start unticked.
          include: d.duplicateOfTxId == null || kind == TxSource.receipt,
        ),
    ];
  }

  List<String> _corrections(_Item item) {
    final o = item.original;
    if (o == null) return const [];
    final f = item.form;
    return [
      if (f.type != o.type) 'type',
      if (f.amountMinor != o.amountMinor) 'amount',
      if (f.currency != o.currency) 'currency',
      if (f.occurredAt.difference(o.occurredAt).inMinutes.abs() > 1) 'occurredAt',
      if (f.merchant.trim() != (o.merchant ?? '').trim()) 'merchant',
      if (f.categoryId != o.categoryId) 'categoryId',
      if (f.accountId != o.accountId) 'accountId',
    ];
  }

  Future<void> _save() async {
    final s = S.of(context);
    final base = ref.read(baseCurrencyProvider);
    final chosen = _items!.where((i) => i.include).toList();
    if (chosen.isEmpty) {
      showSnack(context, s.nothingSelected);
      return;
    }
    for (final i in chosen) {
      final err = i.form.validate(s, base);
      if (err != null) {
        showSnack(context, err);
        return;
      }
    }
    setState(() => _saving = true);
    try {
      final txns = [for (final i in chosen) i.form.toTxn(base, correctedFields: _corrections(i))];
      await ref.read(repoProvider).saveTransactions(txns, receiptId: widget.receiptId);
      if (!mounted) return;
      showSnack(context, s.savedCount(txns.length));
      context.pop();
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _discard() async {
    final s = S.of(context);
    if (!await confirmDialog(context, title: s.discardReceiptTitle, destructive: true, confirmLabel: s.discard)) return;
    await ref.read(repoProvider).discardReceipt(widget.receiptId);
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final receiptAsync = ref.watch(_receiptProvider(widget.receiptId));
    return Scaffold(
      appBar: AppBar(
        title: Text(s.reviewTitle),
        actions: [IconButton(tooltip: s.discard, icon: const Icon(Icons.delete_outline), onPressed: _saving ? null : _discard)],
      ),
      body: AsyncView(
        value: receiptAsync,
        data: (receipt) {
          if (receipt == null) return EmptyState(icon: Icons.hourglass_empty, title: s.receiptNotFound);
          final status = receipt['status'] as String? ?? 'uploaded';
          if (status == 'confirmed' && _items == null) {
            return EmptyState(icon: Icons.check_circle_outline, title: s.alreadySaved);
          }
          if ((status == 'uploaded' || status == 'processing') && _items == null) {
            return _Processing(
              path: receipt['storagePath'] as String?,
              onManual: () => setState(() => _init({...receipt, 'extraction': null})),
              onRetry: status == 'uploaded' ? () => ref.read(captureServiceProvider.notifier).startExtraction(widget.receiptId) : null,
            );
          }
          if (_items == null) _init(receipt);
          return _body(receipt, status == 'failed');
        },
      ),
      bottomNavigationBar: _items == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _saving ? null : _save,
                  icon: _saving ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.check),
                  label: Text(_items!.length > 1 ? s.saveSelected(_items!.where((i) => i.include).length) : s.save),
                ),
              ),
            ),
    );
  }

  Widget _body(Map<String, dynamic> receipt, bool failed) {
    final s = S.of(context);
    final path = receipt['storagePath'] as String?;
    final multi = _items!.length > 1;
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      if (path != null) _ImageHeader(path: path),
      if (failed || _manual)
        _Banner(icon: Icons.edit_note, color: Colors.blueGrey, text: failed ? s.extractionFailed : s.enterManually),
      for (final w in _warnings) _Banner(icon: Icons.warning_amber, color: Colors.orange.shade800, text: w),
      if (_items!.any((i) => i.form.lowConfidence.isNotEmpty))
        _Banner(icon: Icons.error_outline, color: Colors.orange.shade800, text: s.lowConfidenceHint),
      for (final (index, item) in _items!.indexed)
        Card(
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (multi)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: item.include,
                  onChanged: (v) => setState(() => item.include = v ?? false),
                  title: Text(s.transactionN(index + 1)),
                  subtitle: item.form.amountMinor == null ? null : Text(Money.format(item.form.amountMinor!, item.form.currency)),
                ),
              if (item.original?.duplicateOfTxId != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.orange.shade800),
                    icon: const Icon(Icons.content_copy),
                    label: Text(s.possibleDuplicate),
                    onPressed: () => context.push('/transactions/${item.original!.duplicateOfTxId}'),
                  ),
                ),
              if (item.original?.categorySource == 'rule')
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    const Icon(Icons.auto_awesome, size: 16),
                    const SizedBox(width: 6),
                    Expanded(child: Text(s.categoryFromRule, style: Theme.of(context).textTheme.bodySmall)),
                  ]),
                ),
              if (!multi || item.include) TxForm(data: item.form, compact: true, onChanged: () => setState(() {})),
            ]),
          ),
        ),
    ]);
  }
}

class _Processing extends StatelessWidget {
  const _Processing({required this.path, required this.onManual, this.onRetry});
  final String? path;
  final VoidCallback onManual;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return ListView(children: [
      if (path != null) _ImageHeader(path: path!),
      const SizedBox(height: 32),
      const Center(child: CircularProgressIndicator()),
      const SizedBox(height: 16),
      Center(child: Text(s.readingReceipt, style: Theme.of(context).textTheme.titleMedium)),
      const SizedBox(height: 4),
      Center(child: Text(s.readingReceiptHint, textAlign: TextAlign.center)),
      const SizedBox(height: 24),
      Center(child: TextButton(onPressed: onManual, child: Text(s.enterManuallyInstead))),
      if (onRetry != null) Center(child: TextButton(onPressed: onRetry, child: Text(s.retry))),
    ]);
  }
}

class _ImageHeader extends ConsumerWidget {
  const _ImageHeader({required this.path});
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(_imageUrlProvider(path));
    return SizedBox(
      height: 260,
      child: url.when(
        data: (u) => GestureDetector(
          onTap: () => showDialog<void>(
            context: context,
            builder: (c) => Dialog.fullscreen(
              child: Stack(children: [
                InteractiveViewer(maxScale: 6, child: Center(child: Image.network(u))),
                Positioned(top: 8, right: 8, child: SafeArea(child: IconButton.filled(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(c)))),
              ]),
            ),
          ),
          child: Container(color: Colors.black, child: Image.network(u, fit: BoxFit.contain)),
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(child: Icon(Icons.broken_image_outlined, size: 48)),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color))),
        ]),
      );
}
