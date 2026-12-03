import 'package:cloud_firestore/cloud_firestore.dart';

/// Firestore data model (spec §5). All money is integer minor units.

DateTime _date(Object? v) => switch (v) {
      Timestamp t => t.toDate(),
      DateTime d => d,
      String s => DateTime.tryParse(s)?.toLocal() ?? DateTime.now(),
      _ => DateTime.now(),
    };

DateTime? _dateOrNull(Object? v) => v == null ? null : _date(v);

int _int(Object? v, [int fallback = 0]) => switch (v) {
      int i => i,
      num n => n.round(),
      _ => fallback,
    };

int? _intOrNull(Object? v) => v == null ? null : _int(v);

enum AccountType {
  cash,
  bank,
  creditCard('credit_card'),
  ewallet,
  savings,
  investment,

  /// A person you lend to or borrow from. Balance > 0: they owe you; < 0: you owe them.
  person;

  const AccountType([this._wire]);
  final String? _wire;
  String get wire => _wire ?? name;
  static AccountType parse(String? s) => values.firstWhere((v) => v.wire == s, orElse: () => AccountType.cash);

  /// Counted as spendable money in affordability checks.
  bool get isLiquid => this == cash || this == bank || this == ewallet || this == savings;

  /// Money you hold yourself (everything except debts with people).
  bool get isOwn => this != person;
}

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.type,
    required this.currency,
    required this.openingBalanceMinor,
    this.balanceMinor,
    this.archived = false,
    this.color = 0xFF2E7D32,
    this.icon = 'wallet',
    this.sortOrder = 0,
    this.dueAt,
  });

  final String id;
  final String name;
  final AccountType type;
  final String currency;
  final int openingBalanceMinor;

  /// Cached by Cloud Functions; null until the first trigger runs.
  final int? balanceMinor;
  final bool archived;
  final int color;
  final String icon;
  final int sortOrder;

  /// Debts only: when the money should be paid back (optional).
  final DateTime? dueAt;

  int get balance => balanceMinor ?? openingBalanceMinor;
  bool get isPerson => type == AccountType.person;

  Account copyWith({String? name, bool? archived, DateTime? dueAt, bool clearDueAt = false, int? openingBalanceMinor}) => Account(
        id: id,
        name: name ?? this.name,
        type: type,
        currency: currency,
        openingBalanceMinor: openingBalanceMinor ?? this.openingBalanceMinor,
        balanceMinor: balanceMinor,
        archived: archived ?? this.archived,
        color: color,
        icon: icon,
        sortOrder: sortOrder,
        dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
      );

  factory Account.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Account(
      id: d.id,
      name: m['name'] as String? ?? '',
      type: AccountType.parse(m['type'] as String?),
      currency: m['currency'] as String? ?? 'VND',
      openingBalanceMinor: _int(m['openingBalanceMinor']),
      balanceMinor: _intOrNull(m['balanceMinor']),
      archived: m['archived'] as bool? ?? false,
      color: _int(m['color'], 0xFF2E7D32),
      icon: m['icon'] as String? ?? 'wallet',
      sortOrder: _int(m['sortOrder']),
      dueAt: _dateOrNull(m['dueAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'type': type.wire,
        'currency': currency,
        'openingBalanceMinor': openingBalanceMinor,
        'archived': archived,
        'color': color,
        'icon': icon,
        'sortOrder': sortOrder,
        'dueAt': dueAt == null ? null : Timestamp.fromDate(dueAt!),
      };
}

/// A new debt counterpart (person account) with no starting balance.
Account newPerson({required String name, required String currency, int sortOrder = 0, int openingBalanceMinor = 0, DateTime? dueAt}) => Account(
      id: '',
      name: name,
      type: AccountType.person,
      currency: currency,
      openingBalanceMinor: openingBalanceMinor,
      color: 0xFF6D4C41,
      icon: 'person',
      sortOrder: 1000 + sortOrder,
      dueAt: dueAt,
    );

/// Totals across active debts in [currency]: what people owe you and what you owe (both ≥ 0).
({int owedToMe, int iOwe}) debtTotals(Iterable<Account> accounts, String currency) {
  var owed = 0, owe = 0;
  for (final a in accounts) {
    if (!a.isPerson || a.archived || a.currency != currency) continue;
    if (a.balance > 0) owed += a.balance;
    if (a.balance < 0) owe -= a.balance;
  }
  return (owedToMe: owed, iOwe: owe);
}

enum CategoryKind { expense, income }

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.kind,
    this.parentId,
    this.icon = 'category',
    this.color = 0xFF607D8B,
    this.archived = false,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final CategoryKind kind;
  final String? parentId;
  final String icon;
  final int color;
  final bool archived;
  final int sortOrder;

  factory Category.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Category(
      id: d.id,
      name: m['name'] as String? ?? '',
      kind: m['kind'] == 'income' ? CategoryKind.income : CategoryKind.expense,
      parentId: m['parentId'] as String?,
      icon: m['icon'] as String? ?? 'category',
      color: _int(m['color'], 0xFF607D8B),
      archived: m['archived'] as bool? ?? false,
      sortOrder: _int(m['sortOrder']),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'kind': kind.name,
        'parentId': parentId,
        'icon': icon,
        'color': color,
        'archived': archived,
        'sortOrder': sortOrder,
      };
}

enum TxType { expense, income, transfer }

enum TxSource { manual, receipt, quickAdd, screenshot, import, recurring }

extension TxSourceWire on TxSource {
  String get wire => this == TxSource.quickAdd ? 'quick_add' : name;
  static TxSource parse(String? s) =>
      s == 'quick_add' ? TxSource.quickAdd : TxSource.values.firstWhere((v) => v.name == s, orElse: () => TxSource.manual);
}

class LineItem {
  const LineItem({required this.name, this.qty = 1, this.unitPriceMinor, required this.totalMinor});
  final String name;
  final num qty;
  final int? unitPriceMinor;
  final int totalMinor;

  factory LineItem.fromMap(Map<String, dynamic> m) => LineItem(
        name: m['name'] as String? ?? '',
        qty: (m['qty'] as num?) ?? 1,
        unitPriceMinor: _intOrNull(m['unitPriceMinor']),
        totalMinor: _int(m['totalMinor']),
      );

  Map<String, dynamic> toMap() => {'name': name, 'qty': qty, 'unitPriceMinor': unitPriceMinor, 'totalMinor': totalMinor};
}

class AiMeta {
  const AiMeta({required this.model, required this.promptVersion, required this.confidence, this.correctedFields = const []});
  final String model;
  final String promptVersion;
  final double confidence;
  final List<String> correctedFields;

  factory AiMeta.fromMap(Map<String, dynamic> m) => AiMeta(
        model: m['model'] as String? ?? '',
        promptVersion: m['promptVersion'] as String? ?? '',
        confidence: (m['confidence'] as num?)?.toDouble() ?? 0,
        correctedFields: (m['correctedFields'] as List?)?.cast<String>() ?? const [],
      );

  Map<String, dynamic> toMap() =>
      {'model': model, 'promptVersion': promptVersion, 'confidence': confidence, 'correctedFields': correctedFields};
}

class Txn {
  const Txn({
    required this.id,
    required this.type,
    required this.amountMinor,
    required this.currency,
    required this.amountBaseMinor,
    required this.accountId,
    required this.occurredAt,
    this.fxRateToBase,
    this.toAccountId,
    this.toAmountMinor,
    this.categoryId,
    this.merchant,
    this.note,
    this.tags = const [],
    this.lineItems = const [],
    this.taxMinor,
    this.tipMinor,
    this.source = TxSource.manual,
    this.receiptId,
    this.recurringRuleId,
    this.splitGroupId,
    this.ai,
  });

  final String id;
  final TxType type;
  final int amountMinor;
  final String currency;
  final double? fxRateToBase;
  final int amountBaseMinor;
  final String accountId;
  final String? toAccountId;
  final int? toAmountMinor;
  final String? categoryId;
  final String? merchant;
  final String? note;
  final List<String> tags;
  final List<LineItem> lineItems;
  final int? taxMinor;
  final int? tipMinor;
  final DateTime occurredAt;
  final TxSource source;
  final String? receiptId;
  final String? recurringRuleId;
  final String? splitGroupId;
  final AiMeta? ai;

  /// Signed amount from the perspective of [accountId] (expense negative).
  int get signedBase => switch (type) {
        TxType.expense => -amountBaseMinor,
        TxType.income => amountBaseMinor,
        TxType.transfer => 0,
      };

  factory Txn.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Txn(
      id: d.id,
      type: TxType.values.firstWhere((t) => t.name == m['type'], orElse: () => TxType.expense),
      amountMinor: _int(m['amountMinor']),
      currency: m['currency'] as String? ?? 'VND',
      fxRateToBase: (m['fxRateToBase'] as num?)?.toDouble(),
      amountBaseMinor: _int(m['amountBaseMinor'], _int(m['amountMinor'])),
      accountId: m['accountId'] as String? ?? '',
      toAccountId: m['toAccountId'] as String?,
      toAmountMinor: _intOrNull(m['toAmountMinor']),
      categoryId: m['categoryId'] as String?,
      merchant: m['merchant'] as String?,
      note: m['note'] as String?,
      tags: (m['tags'] as List?)?.cast<String>() ?? const [],
      lineItems: (m['lineItems'] as List?)?.map((e) => LineItem.fromMap(Map<String, dynamic>.from(e as Map))).toList() ??
          const [],
      taxMinor: _intOrNull(m['taxMinor']),
      tipMinor: _intOrNull(m['tipMinor']),
      occurredAt: _date(m['occurredAt']),
      source: TxSourceWire.parse(m['source'] as String?),
      receiptId: m['receiptId'] as String?,
      recurringRuleId: m['recurringRuleId'] as String?,
      splitGroupId: m['splitGroupId'] as String?,
      ai: m['ai'] is Map ? AiMeta.fromMap(Map<String, dynamic>.from(m['ai'] as Map)) : null,
    );
  }

  Map<String, dynamic> toMap({required String? merchantNormalized}) => {
        'type': type.name,
        'amountMinor': amountMinor,
        'currency': currency,
        'fxRateToBase': fxRateToBase,
        'amountBaseMinor': amountBaseMinor,
        'accountId': accountId,
        'toAccountId': type == TxType.transfer ? toAccountId : null,
        'toAmountMinor': type == TxType.transfer ? toAmountMinor : null,
        'categoryId': type == TxType.transfer ? null : categoryId,
        'merchant': merchant,
        'merchantNormalized': merchantNormalized,
        'note': note,
        'tags': tags,
        'lineItems': lineItems.map((e) => e.toMap()).toList(),
        'taxMinor': taxMinor,
        'tipMinor': tipMinor,
        'occurredAt': Timestamp.fromDate(occurredAt),
        'source': source.wire,
        'receiptId': receiptId,
        'recurringRuleId': recurringRuleId,
        'splitGroupId': splitGroupId,
        'ai': ai?.toMap(),
      };

  Txn copyWith({
    String? id,
    TxType? type,
    int? amountMinor,
    String? currency,
    double? fxRateToBase,
    int? amountBaseMinor,
    String? accountId,
    String? toAccountId,
    String? categoryId,
    String? merchant,
    String? note,
    DateTime? occurredAt,
    String? splitGroupId,
    List<LineItem>? lineItems,
    TxSource? source,
  }) =>
      Txn(
        id: id ?? this.id,
        type: type ?? this.type,
        amountMinor: amountMinor ?? this.amountMinor,
        currency: currency ?? this.currency,
        fxRateToBase: fxRateToBase ?? this.fxRateToBase,
        amountBaseMinor: amountBaseMinor ?? this.amountBaseMinor,
        accountId: accountId ?? this.accountId,
        toAccountId: toAccountId ?? this.toAccountId,
        toAmountMinor: toAmountMinor,
        categoryId: categoryId ?? this.categoryId,
        merchant: merchant ?? this.merchant,
        note: note ?? this.note,
        tags: tags,
        lineItems: lineItems ?? this.lineItems,
        taxMinor: taxMinor,
        tipMinor: tipMinor,
        occurredAt: occurredAt ?? this.occurredAt,
        source: source ?? this.source,
        receiptId: receiptId,
        recurringRuleId: recurringRuleId,
        splitGroupId: splitGroupId ?? this.splitGroupId,
        ai: ai,
      );
}

class Budget {
  const Budget({required this.id, required this.categoryId, required this.amountMinor, this.currency = 'VND', this.alertThresholds = const [0.8, 1.0]});
  final String id;
  final String categoryId;
  final int amountMinor;
  final String currency;
  final List<double> alertThresholds;

  factory Budget.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Budget(
      id: d.id,
      categoryId: m['categoryId'] as String? ?? '',
      amountMinor: _int(m['amountMinor']),
      currency: m['currency'] as String? ?? 'VND',
      alertThresholds: (m['alertThresholds'] as List?)?.map((e) => (e as num).toDouble()).toList() ?? const [0.8, 1.0],
    );
  }

  Map<String, dynamic> toMap() =>
      {'categoryId': categoryId, 'period': 'monthly', 'amountMinor': amountMinor, 'currency': currency, 'alertThresholds': alertThresholds};
}

class Goal {
  const Goal({required this.id, required this.name, required this.targetMinor, this.savedMinor = 0, this.targetDate, this.accountId, this.color = 0xFF1565C0});
  final String id;
  final String name;
  final int targetMinor;
  final int savedMinor;
  final DateTime? targetDate;

  /// When linked, progress follows that account's balance instead of [savedMinor].
  final String? accountId;
  final int color;

  factory Goal.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Goal(
      id: d.id,
      name: m['name'] as String? ?? '',
      targetMinor: _int(m['targetMinor']),
      savedMinor: _int(m['savedMinor']),
      targetDate: _dateOrNull(m['targetDate']),
      accountId: m['accountId'] as String?,
      color: _int(m['color'], 0xFF1565C0),
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'targetMinor': targetMinor,
        'savedMinor': savedMinor,
        'targetDate': targetDate == null ? null : Timestamp.fromDate(targetDate!),
        'accountId': accountId,
        'color': color,
      };
}

class MonthlyStats {
  const MonthlyStats({required this.month, this.incomeMinor = 0, this.expenseMinor = 0, this.txCount = 0, this.byCategory = const {}, this.incomeByCategory = const {}});
  final String month;
  final int incomeMinor;
  final int expenseMinor;
  final int txCount;
  final Map<String, int> byCategory;
  final Map<String, int> incomeByCategory;

  int get netMinor => incomeMinor - expenseMinor;

  static Map<String, int> _intMap(Object? v) =>
      v is Map ? v.map((k, val) => MapEntry(k as String, _int(val))) : const <String, int>{};

  factory MonthlyStats.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return MonthlyStats(
      month: d.id,
      incomeMinor: _int(m['incomeMinor']),
      expenseMinor: _int(m['expenseMinor']),
      txCount: _int(m['txCount']),
      byCategory: _intMap(m['byCategory']),
      incomeByCategory: _intMap(m['incomeByCategory']),
    );
  }
}

enum Cadence { weekly, monthly, yearly }

class RecurringRule {
  const RecurringRule({
    required this.id,
    required this.merchant,
    required this.amountMinor,
    required this.cadence,
    required this.nextExpectedAt,
    this.currency = 'VND',
    this.type = TxType.expense,
    this.categoryId,
    this.accountId,
    this.active = true,
    this.autoCreate = false,
    this.source = 'manual',
  });

  final String id;
  final String merchant;
  final int amountMinor;
  final String currency;
  final TxType type;
  final Cadence cadence;
  final DateTime nextExpectedAt;
  final String? categoryId;
  final String? accountId;
  final bool active;
  final bool autoCreate;

  /// "manual" or "detected" (suggested by the weekly digest).
  final String source;

  factory RecurringRule.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return RecurringRule(
      id: d.id,
      merchant: m['merchant'] as String? ?? '',
      amountMinor: _int(m['amountMinor']),
      currency: m['currency'] as String? ?? 'VND',
      type: m['type'] == 'income' ? TxType.income : TxType.expense,
      cadence: Cadence.values.firstWhere((c) => c.name == m['cadence'], orElse: () => Cadence.monthly),
      nextExpectedAt: _date(m['nextExpectedAt']),
      categoryId: m['categoryId'] as String?,
      accountId: m['accountId'] as String?,
      active: m['active'] as bool? ?? true,
      autoCreate: m['autoCreate'] as bool? ?? false,
      source: m['source'] as String? ?? 'manual',
    );
  }

  Map<String, dynamic> toMap({required String? merchantNormalized}) => {
        'merchant': merchant,
        'merchantNormalized': merchantNormalized,
        'amountMinor': amountMinor,
        'amountBaseMinor': amountMinor,
        'currency': currency,
        'type': type.name,
        'cadence': cadence.name,
        'nextExpectedAt': Timestamp.fromDate(nextExpectedAt),
        'categoryId': categoryId,
        'accountId': accountId,
        'active': active,
        'autoCreate': autoCreate,
        'source': source,
      };
}

class Insight {
  const Insight({required this.id, required this.kind, required this.title, required this.body, required this.createdAt, this.rating, this.readAt, this.data = const {}});
  final String id;
  final String kind; // digest | anomaly | budget | subscription
  final String title;
  final String body;
  final DateTime createdAt;
  final int? rating; // 1 = useful, -1 = not useful
  final DateTime? readAt;
  final Map<String, dynamic> data;

  factory Insight.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Insight(
      id: d.id,
      kind: m['kind'] as String? ?? 'digest',
      title: m['title'] as String? ?? '',
      body: m['body'] as String? ?? '',
      createdAt: _date(m['createdAt']),
      rating: _intOrNull(m['rating']),
      readAt: _dateOrNull(m['readAt']),
      data: m['data'] is Map ? Map<String, dynamic>.from(m['data'] as Map) : const {},
    );
  }
}

class MerchantRule {
  const MerchantRule({required this.merchantNormalized, required this.categoryId, this.merchant, this.hits = 0});
  final String merchantNormalized;
  final String categoryId;
  final String? merchant;
  final int hits;

  factory MerchantRule.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return MerchantRule(
      merchantNormalized: d.id,
      categoryId: m['categoryId'] as String? ?? '',
      merchant: m['merchant'] as String?,
      hits: _int(m['hits']),
    );
  }
}

class UserProfile {
  const UserProfile({this.displayName, this.baseCurrency = 'VND', this.locale = 'vi-VN', this.timezone = 'Asia/Ho_Chi_Minh', this.onboarded = false});
  final String? displayName;
  final String baseCurrency;
  final String locale;
  final String timezone;
  final bool onboarded;

  factory UserProfile.fromMap(Map<String, dynamic>? m) => UserProfile(
        displayName: m?['displayName'] as String?,
        baseCurrency: m?['baseCurrency'] as String? ?? 'VND',
        locale: m?['locale'] as String? ?? 'vi-VN',
        timezone: m?['timezone'] as String? ?? 'Asia/Ho_Chi_Minh',
        onboarded: m?['onboarded'] as bool? ?? false,
      );
}

/// A transaction proposed by AI extraction, waiting for review (functions/src/schemas.ts DraftTransaction).
class Draft {
  Draft({
    required this.type,
    required this.amountMinor,
    required this.currency,
    required this.occurredAt,
    this.merchant,
    this.categoryId,
    this.accountId,
    this.toAccountId,
    this.note,
    this.taxMinor,
    this.tipMinor,
    this.lineItems = const [],
    this.paymentMethod,
    this.confidence = 1,
    this.lowConfidenceFields = const [],
    this.duplicateOfTxId,
    this.categorySource = 'none',
    this.newPersonName,
    this.newPersonIsSource = false,
  });

  TxType type;
  int amountMinor;
  String currency;
  DateTime occurredAt;
  String? merchant;
  String? categoryId;
  String? accountId;
  String? toAccountId;
  String? note;
  int? taxMinor;
  int? tipMinor;
  List<LineItem> lineItems;
  String? paymentMethod;
  double confidence;
  List<String> lowConfidenceFields;
  String? duplicateOfTxId;
  String categorySource;

  /// Debt with someone not tracked yet: create this person on save.
  String? newPersonName;

  /// True when the new person is the transfer source (they gave the user money).
  bool newPersonIsSource;

  factory Draft.fromMap(Map<String, dynamic> m) => Draft(
        type: TxType.values.firstWhere((t) => t.name == m['type'], orElse: () => TxType.expense),
        amountMinor: _int(m['amountMinor']),
        currency: m['currency'] as String? ?? 'VND',
        occurredAt: _date(m['occurredAt']),
        merchant: m['merchant'] as String?,
        categoryId: m['categoryId'] as String?,
        accountId: m['accountId'] as String?,
        toAccountId: m['toAccountId'] as String?,
        note: m['note'] as String?,
        taxMinor: _intOrNull(m['taxMinor']),
        tipMinor: _intOrNull(m['tipMinor']),
        lineItems: (m['lineItems'] as List?)?.map((e) => LineItem.fromMap(Map<String, dynamic>.from(e as Map))).toList() ?? const [],
        paymentMethod: m['paymentMethod'] as String?,
        confidence: (m['confidence'] as num?)?.toDouble() ?? 1,
        lowConfidenceFields: (m['lowConfidenceFields'] as List?)?.cast<String>() ?? const [],
        duplicateOfTxId: m['duplicateOfTxId'] as String?,
        categorySource: m['categorySource'] as String? ?? 'none',
        newPersonName: (m['newPerson'] as Map?)?['name'] as String?,
        newPersonIsSource: (m['newPerson'] as Map?)?['side'] == 'from',
      );

  /// Snapshot of the AI's original values, to record which fields the user corrected.
  Map<String, Object?> fingerprint() => {
        'type': type.name,
        'amount': amountMinor,
        'currency': currency,
        'occurredAt': occurredAt.millisecondsSinceEpoch ~/ 60000,
        'merchant': merchant,
        'categoryId': categoryId,
        'accountId': accountId,
        'note': note,
      };
}

class Extraction {
  const Extraction({required this.receiptId, required this.kind, required this.model, required this.promptVersion, required this.drafts, required this.warnings});
  final String receiptId;
  final String kind;
  final String model;
  final String promptVersion;
  final List<Draft> drafts;
  final List<String> warnings;

  factory Extraction.fromMap(Map<String, dynamic> m) => Extraction(
        receiptId: m['receiptId'] as String? ?? '',
        kind: m['kind'] as String? ?? 'receipt',
        model: m['model'] as String? ?? '',
        promptVersion: m['promptVersion'] as String? ?? '',
        drafts: (m['drafts'] as List?)?.map((e) => Draft.fromMap(Map<String, dynamic>.from(e as Map))).toList() ?? [],
        warnings: (m['warnings'] as List?)?.cast<String>() ?? const [],
      );
}

class ChartSeries {
  const ChartSeries(this.label, this.valueMinor);
  final String label;
  final int valueMinor;
}

class ChartSpec {
  const ChartSpec({required this.type, required this.title, required this.currency, required this.series});
  final String type; // bar | line | donut
  final String title;
  final String currency;
  final List<ChartSeries> series;

  static ChartSpec? fromMap(Object? v) {
    if (v is! Map) return null;
    final m = Map<String, dynamic>.from(v);
    return ChartSpec(
      type: m['type'] as String? ?? 'bar',
      title: m['title'] as String? ?? '',
      currency: m['currency'] as String? ?? 'VND',
      series: (m['series'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .map((e) => ChartSeries(e['label'] as String? ?? '', _int(e['valueMinor'])))
              .toList() ??
          const [],
    );
  }
}

class ChatMessage {
  const ChatMessage({required this.id, required this.role, required this.text, required this.createdAt, this.chart});
  final String id;
  final String role;
  final String text;
  final DateTime createdAt;
  final ChartSpec? chart;

  bool get isUser => role == 'user';

  factory ChatMessage.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return ChatMessage(
      id: d.id,
      role: m['role'] as String? ?? 'model',
      text: m['text'] as String? ?? '',
      createdAt: _date(m['createdAt']),
      chart: ChartSpec.fromMap(m['chart']),
    );
  }
}
