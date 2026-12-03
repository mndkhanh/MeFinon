import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/icons.dart';
import '../../ui/widgets.dart';

/// Mutable form state shared by the manual editor and the AI review screen.
class TxFormData {
  TxFormData({
    this.id = '',
    this.type = TxType.expense,
    this.amountMinor,
    required this.currency,
    this.fxRate,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    this.merchant = '',
    this.note = '',
    this.tags = const [],
    DateTime? occurredAt,
    this.lineItems = const [],
    this.taxMinor,
    this.tipMinor,
    this.source = TxSource.manual,
    this.receiptId,
    this.splitGroupId,
    this.recurringRuleId,
    Set<String>? lowConfidence,
    this.ai,
    this.newPersonName,
    this.newPersonIsSource = false,
  })  : occurredAt = occurredAt ?? DateTime.now(),
        // Mutable: fields are un-flagged as the user edits them.
        lowConfidence = lowConfidence ?? <String>{};

  String id;
  TxType type;
  int? amountMinor;
  String currency;
  double? fxRate; // 1 unit of [currency] in base currency (major units)
  String? accountId;
  String? toAccountId;
  String? categoryId;
  String merchant;
  String note;
  List<String> tags;
  DateTime occurredAt;
  List<LineItem> lineItems;
  int? taxMinor;
  int? tipMinor;
  TxSource source;
  String? receiptId;
  String? splitGroupId;
  String? recurringRuleId;
  Set<String> lowConfidence;
  AiMeta? ai;

  /// Debt with a person who is not tracked yet: created on save if that side is still empty.
  String? newPersonName;
  bool newPersonIsSource;

  /// The side that will become the new person, while it is still unset.
  bool get pendingNewPersonFrom => newPersonName != null && newPersonIsSource && accountId == null;
  bool get pendingNewPersonTo => newPersonName != null && !newPersonIsSource && type == TxType.transfer && toAccountId == null;

  factory TxFormData.fromTxn(Txn t) => TxFormData(
        id: t.id,
        type: t.type,
        amountMinor: t.amountMinor,
        currency: t.currency,
        fxRate: t.fxRateToBase,
        accountId: t.accountId,
        toAccountId: t.toAccountId,
        categoryId: t.categoryId,
        merchant: t.merchant ?? '',
        note: t.note ?? '',
        tags: [...t.tags],
        occurredAt: t.occurredAt,
        lineItems: t.lineItems,
        taxMinor: t.taxMinor,
        tipMinor: t.tipMinor,
        source: t.source,
        receiptId: t.receiptId,
        splitGroupId: t.splitGroupId,
        recurringRuleId: t.recurringRuleId,
        ai: t.ai,
      );

  factory TxFormData.fromDraft(Draft d, {required TxSource source, String? receiptId, required AiMeta ai}) => TxFormData(
        type: d.type,
        amountMinor: d.amountMinor > 0 ? d.amountMinor : null,
        currency: d.currency,
        accountId: d.accountId,
        toAccountId: d.toAccountId,
        categoryId: d.categoryId,
        merchant: d.merchant ?? '',
        note: d.note ?? '',
        occurredAt: d.occurredAt,
        lineItems: d.lineItems,
        taxMinor: d.taxMinor,
        tipMinor: d.tipMinor,
        source: source,
        receiptId: receiptId,
        lowConfidence: {...d.lowConfidenceFields},
        ai: ai,
        newPersonName: d.newPersonName,
        newPersonIsSource: d.newPersonIsSource,
      );

  /// Returns null if valid, else a localized error.
  String? validate(S s, String baseCurrency) {
    if (amountMinor == null || amountMinor! <= 0) return s.errorAmountRequired;
    if (accountId == null && !pendingNewPersonFrom) return s.errorAccountRequired;
    if (type == TxType.transfer && !pendingNewPersonTo && (toAccountId == null || toAccountId == accountId)) return s.errorToAccount;
    if (currency != baseCurrency && (fxRate == null || fxRate! <= 0)) return s.errorFxRate;
    return null;
  }

  int amountBase(String baseCurrency) {
    if (currency == baseCurrency || fxRate == null) return amountMinor ?? 0;
    final major = Money.toMajor(amountMinor ?? 0, currency) * fxRate!;
    return Money.toMinor(major, baseCurrency);
  }

  Txn toTxn(String baseCurrency, {List<String> correctedFields = const []}) => Txn(
        id: id,
        type: type,
        amountMinor: amountMinor ?? 0,
        currency: currency,
        fxRateToBase: currency == baseCurrency ? null : fxRate,
        amountBaseMinor: amountBase(baseCurrency),
        accountId: accountId ?? '',
        toAccountId: type == TxType.transfer ? toAccountId : null,
        categoryId: type == TxType.transfer ? null : categoryId,
        // Lengths match firestore.rules (merchant ≤ 120, note ≤ 1000).
        merchant: merchant.trim().isEmpty ? null : _clip(merchant.trim(), 120),
        note: note.trim().isEmpty ? null : _clip(note.trim(), 1000),
        tags: tags,
        occurredAt: occurredAt,
        lineItems: lineItems,
        taxMinor: taxMinor,
        tipMinor: tipMinor,
        source: source,
        receiptId: receiptId,
        splitGroupId: splitGroupId,
        recurringRuleId: recurringRuleId,
        ai: ai == null
            ? null
            : AiMeta(model: ai!.model, promptVersion: ai!.promptVersion, confidence: ai!.confidence, correctedFields: correctedFields),
      );
}

String _clip(String s, int max) => s.length <= max ? s : s.substring(0, max);

/// The transaction form. Fields the AI was unsure about are highlighted.
class TxForm extends ConsumerStatefulWidget {
  const TxForm({super.key, required this.data, this.onChanged, this.compact = false});
  final TxFormData data;
  final VoidCallback? onChanged;
  final bool compact;

  @override
  ConsumerState<TxForm> createState() => _TxFormState();
}

class _TxFormState extends ConsumerState<TxForm> {
  late final _amount = TextEditingController(
    text: widget.data.amountMinor == null ? '' : Money.toInput(widget.data.amountMinor!, widget.data.currency),
  );
  late final _merchant = TextEditingController(text: widget.data.merchant);
  late final _note = TextEditingController(text: widget.data.note);
  late final _fx = TextEditingController(text: widget.data.fxRate?.toString() ?? '');
  late final _tags = TextEditingController(text: widget.data.tags.map((t) => '#$t').join(' '));

  TxFormData get d => widget.data;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _defaults());
  }

  void _defaults() {
    if (!mounted) return;
    _defaultAccount(ref.read(activeAccountsProvider));
    _loadFx();
  }

  /// Pre-selects the first account; also runs when accounts arrive after the form opened.
  void _defaultAccount(List<Account> accounts) {
    final own = accounts.where((a) => a.type.isOwn);
    if (d.accountId == null && own.isNotEmpty && !d.pendingNewPersonFrom) _changed(() => d.accountId = own.first.id);
  }

  void _loadFx() {
    final base = ref.read(baseCurrencyProvider);
    if (d.currency != base && d.fxRate == null) {
      final saved = ref.read(sharedPrefsProvider).getDouble('fx_${d.currency}_$base');
      if (saved != null) {
        d.fxRate = saved;
        _fx.text = _fmtRate(saved);
      }
    }
  }

  String _fmtRate(double r) => r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString();

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    _note.dispose();
    _fx.dispose();
    _tags.dispose();
    super.dispose();
  }

  void _changed(VoidCallback fn) {
    setState(fn);
    widget.onChanged?.call();
  }

  InputDecoration _dec(String label, String field, {Widget? prefix, Widget? suffix, String? helper}) {
    final low = d.lowConfidence.contains(field);
    final warn = Colors.orange.shade700;
    return InputDecoration(
      labelText: label,
      prefixIcon: prefix,
      suffixIcon: low ? Tooltip(message: S.of(context).checkThis, child: Icon(Icons.error_outline, color: warn)) : suffix,
      helperText: helper,
      enabledBorder: low ? OutlineInputBorder(borderSide: BorderSide(color: warn, width: 1.5)) : null,
      border: const OutlineInputBorder(),
    );
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: d.occurredAt,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 366)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(d.occurredAt));
    _changed(() {
      d.occurredAt = DateTime(date.year, date.month, date.day, time?.hour ?? d.occurredAt.hour, time?.minute ?? d.occurredAt.minute);
      d.lowConfidence.remove('occurredAt');
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final base = ref.watch(baseCurrencyProvider);
    final accounts = ref.watch(activeAccountsProvider);
    ref.listen(activeAccountsProvider, (_, next) => _defaultAccount(next));
    final allAccounts = ref.watch(accountMapProvider);
    final cats = ref.watch(categoriesProvider).value ?? const <Category>[];
    final catMap = ref.watch(categoryMapProvider);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final cat = d.categoryId == null ? null : catMap[d.categoryId];
    // Keep archived-but-selected accounts selectable while editing old transactions.
    final accountChoices = [...accounts.where((a) => a.type.isOwn), ...accounts.where((a) => a.isPerson), if (d.accountId != null && !accounts.any((a) => a.id == d.accountId) && allAccounts[d.accountId] != null) allAccounts[d.accountId]!];
    const gap = SizedBox(height: 14);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SegmentedButton<TxType>(
        segments: [
          ButtonSegment(value: TxType.expense, label: Text(s.expense), icon: const Icon(Icons.arrow_upward)),
          ButtonSegment(value: TxType.income, label: Text(s.incomeType), icon: const Icon(Icons.arrow_downward)),
          ButtonSegment(value: TxType.transfer, label: Text(s.transfer), icon: const Icon(Icons.swap_horiz)),
        ],
        selected: {d.type},
        onSelectionChanged: (v) => _changed(() {
          final kindChanged = (d.type == TxType.income) != (v.first == TxType.income);
          d.type = v.first;
          if (kindChanged) d.categoryId = null;
          d.lowConfidence.remove('type');
        }),
      ),
      gap,
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextField(
            controller: _amount,
            autofocus: d.id.isEmpty && d.amountMinor == null && !widget.compact,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: Theme.of(context).textTheme.headlineSmall,
            decoration: _dec(s.amount, 'amount', helper: s.amountHelper),
            onChanged: (v) => _changed(() {
              d.amountMinor = Money.parse(v, d.currency);
              d.lowConfidence.remove('amount');
            }),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 96,
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: d.currency,
            decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 18)),
            items: {base, ...Money.commonCurrencies, d.currency}.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
            onChanged: (v) => _changed(() {
              d.currency = v ?? base;
              d.amountMinor = Money.parse(_amount.text, d.currency);
              d.fxRate = null;
              _fx.clear();
              _loadFx();
            }),
          ),
        ),
      ]),
      if (d.currency != base) ...[
        gap,
        TextField(
          controller: _fx,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: _dec(s.fxRateLabel(d.currency, base), 'fx',
              helper: d.amountMinor == null || d.fxRate == null ? null : '≈ ${Money.format(d.amountBase(base), base)}'),
          onChanged: (v) => _changed(() {
            d.fxRate = double.tryParse(v.replaceAll(',', '.'));
            if (d.fxRate != null) ref.read(sharedPrefsProvider).setDouble('fx_${d.currency}_$base', d.fxRate!);
          }),
        ),
      ],
      gap,
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: accountChoices.any((a) => a.id == d.accountId) ? d.accountId : null,
        decoration: _dec(d.type == TxType.transfer ? s.fromAccount : s.account, 'accountId',
            prefix: const Icon(Icons.account_balance_wallet_outlined),
            helper: d.pendingNewPersonFrom ? s.newPersonWillBeAdded(d.newPersonName!) : null),
        items: [
          for (final a in accountChoices)
            DropdownMenuItem(
              value: a.id,
              child: Row(children: [
                Icon(iconFor(a.icon), size: 18, color: Color(a.color)),
                const SizedBox(width: 8),
                Flexible(child: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
            ),
        ],
        onChanged: (v) => _changed(() {
          d.accountId = v;
          d.lowConfidence.remove('accountId');
        }),
      ),
      if (d.type == TxType.transfer) ...[
        gap,
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: accountChoices.any((a) => a.id == d.toAccountId) ? d.toAccountId : null,
          decoration: _dec(s.toAccount, 'toAccountId',
              prefix: const Icon(Icons.call_received), helper: d.pendingNewPersonTo ? s.newPersonWillBeAdded(d.newPersonName!) : null),
          items: [
            for (final a in accountChoices.where((a) => a.id != d.accountId))
              DropdownMenuItem(
                value: a.id,
                child: Row(children: [
                  Icon(iconFor(a.icon), size: 18, color: Color(a.color)),
                  const SizedBox(width: 8),
                  Flexible(child: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ),
          ],
          onChanged: (v) => _changed(() {
            d.toAccountId = v;
            d.lowConfidence.remove('toAccountId');
          }),
        ),
      ] else ...[
        gap,
        InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () async {
            final c = await pickCategory(context, cats, d.type == TxType.income ? CategoryKind.income : CategoryKind.expense, selectedId: d.categoryId);
            if (c != null) {
              _changed(() {
                d.categoryId = c.id;
                d.lowConfidence.remove('categoryId');
              });
            }
          },
          child: InputDecorator(
            decoration: _dec(s.category, 'categoryId', suffix: const Icon(Icons.arrow_drop_down)),
            child: Row(children: [
              CategoryAvatar(category: cat, size: 26),
              const SizedBox(width: 10),
              Expanded(child: Text(cat?.name ?? s.chooseCategory, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ),
        ),
        gap,
        TextField(
          controller: _merchant,
          maxLength: 120,
          textCapitalization: TextCapitalization.words,
          decoration: _dec(s.merchant, 'merchant', prefix: const Icon(Icons.storefront_outlined)),
          onChanged: (v) => _changed(() {
            d.merchant = v;
            d.lowConfidence.remove('merchant');
          }),
        ),
      ],
      gap,
      InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: _pickDate,
        child: InputDecorator(
          decoration: _dec(s.dateTime, 'occurredAt', prefix: const Icon(Icons.event_outlined)),
          child: Text(Dates.dateTime(d.occurredAt, locale)),
        ),
      ),
      gap,
      TextField(
        controller: _note,
        maxLines: null,
        maxLength: 1000,
        decoration: _dec(s.note, 'note', prefix: const Icon(Icons.notes)),
        onChanged: (v) => _changed(() => d.note = v),
      ),
      if (!widget.compact) ...[
        gap,
        TextField(
          controller: _tags,
          decoration: _dec(s.tags, 'tags', prefix: const Icon(Icons.tag), helper: s.tagsHelper),
          onChanged: (v) => _changed(() => d.tags = v
              .split(RegExp(r'[\s,]+'))
              .map((t) => t.replaceFirst('#', '').trim())
              .where((t) => t.isNotEmpty)
              .toSet()
              .toList()),
        ),
      ],
      if (d.lineItems.isNotEmpty) ...[
        gap,
        _LineItems(items: d.lineItems, currency: d.currency, taxMinor: d.taxMinor, tipMinor: d.tipMinor, flagged: d.lowConfidence.contains('lineItems')),
      ],
    ]);
  }
}

class _LineItems extends StatelessWidget {
  const _LineItems({required this.items, required this.currency, this.taxMinor, this.tipMinor, this.flagged = false});
  final List<LineItem> items;
  final String currency;
  final int? taxMinor;
  final int? tipMinor;
  final bool flagged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      shape: flagged ? RoundedRectangleBorder(side: BorderSide(color: Colors.orange.shade700), borderRadius: BorderRadius.circular(12)) : null,
      child: ExpansionTile(
        initiallyExpanded: flagged,
        title: Text(s.lineItemsCount(items.length)),
        subtitle: flagged ? Text(s.lineItemsMismatch, style: TextStyle(color: Colors.orange.shade800)) : null,
        children: [
          for (final li in items)
            ListTile(
              dense: true,
              title: Text(li.name),
              subtitle: li.unitPriceMinor == null ? null : Text('${_qty(li.qty)} × ${Money.format(li.unitPriceMinor!, currency)}'),
              trailing: Text(Money.format(li.totalMinor, currency), style: t.textTheme.bodyMedium),
            ),
          if (taxMinor != null) ListTile(dense: true, title: Text(s.tax), trailing: Text(Money.format(taxMinor!, currency))),
          if (tipMinor != null) ListTile(dense: true, title: Text(s.tip), trailing: Text(Money.format(tipMinor!, currency))),
        ],
      ),
    );
  }

  String _qty(num q) => q == q.roundToDouble() ? q.toInt().toString() : q.toString();
}
