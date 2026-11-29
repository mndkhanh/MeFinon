import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/text.dart';
import 'defaults.dart';
import 'models.dart';

/// All Firestore access for one signed-in user. Everything lives under users/{uid}.
class LedgerRepository {
  LedgerRepository(this.db, this.uid);

  final FirebaseFirestore db;
  final String uid;

  DocumentReference<Map<String, dynamic>> get userDoc => db.collection('users').doc(uid);
  CollectionReference<Map<String, dynamic>> col(String name) => userDoc.collection(name);

  // ---------- Profile & onboarding ----------

  Stream<UserProfile> watchProfile() => userDoc.snapshots().map((s) => UserProfile.fromMap(s.data()));

  Future<void> updateProfile({String? baseCurrency, String? locale, String? displayName}) => userDoc.set({
        'baseCurrency': ?baseCurrency,
        'locale': ?locale,
        'displayName': ?displayName,
      }, SetOptions(merge: true));

  /// Creates the profile, default categories and starter accounts. Idempotent.
  Future<void> onboard({
    required String baseCurrency,
    required String locale,
    required String timezone,
    required String? displayName,
    required List<({String name, AccountType type, int openingMinor})> accounts,
  }) async {
    final batch = db.batch();
    final vi = locale.startsWith('vi');
    var order = 0;
    for (final c in defaultCategories) {
      batch.set(col('categories').doc(c.key), Category(
        id: c.key,
        name: vi ? c.vi : c.en,
        kind: c.kind,
        icon: c.icon,
        color: c.color,
        sortOrder: order++,
      ).toMap());
    }
    var i = 0;
    for (final a in accounts) {
      final icon = switch (a.type) {
        AccountType.bank => 'account_balance',
        AccountType.creditCard => 'credit_card',
        AccountType.ewallet => 'phone_iphone',
        AccountType.savings => 'savings',
        AccountType.investment => 'trending_up',
        AccountType.cash => 'wallet',
        AccountType.person => 'person',
      };
      batch.set(col('accounts').doc(), Account(
        id: '',
        name: a.name,
        type: a.type,
        currency: baseCurrency,
        openingBalanceMinor: a.openingMinor,
        icon: icon,
        color: paletteColors[(i * 3) % paletteColors.length],
        sortOrder: i++,
      ).toMap());
    }
    batch.set(userDoc, {
      'displayName': displayName,
      'baseCurrency': baseCurrency,
      'locale': locale,
      'timezone': timezone,
      'createdAt': FieldValue.serverTimestamp(),
      'onboarded': true,
    }, SetOptions(merge: true));
    await batch.commit();
  }

  Future<void> addFcmToken(String token) =>
      userDoc.set({'fcmTokens': FieldValue.arrayUnion([token])}, SetOptions(merge: true));

  // ---------- Accounts ----------

  Stream<List<Account>> watchAccounts() => col('accounts').orderBy('sortOrder').snapshots().map(
        (s) => s.docs.map(Account.fromDoc).toList(),
      );

  Future<String> saveAccount(Account a) async {
    if (a.id.isEmpty) {
      final ref = await col('accounts').add(a.toMap());
      return ref.id;
    }
    await col('accounts').doc(a.id).set(a.toMap(), SetOptions(merge: true));
    return a.id;
  }

  Future<bool> accountHasTransactions(String accountId) async {
    final a = await col('transactions').where('accountId', isEqualTo: accountId).limit(1).get();
    if (a.docs.isNotEmpty) return true;
    final b = await col('transactions').where('toAccountId', isEqualTo: accountId).limit(1).get();
    return b.docs.isNotEmpty;
  }

  Future<void> deleteAccount(String id) => col('accounts').doc(id).delete();

  // ---------- Debts (people) ----------

  /// Returns the active person account with this name (case/accent-insensitive), creating it if needed.
  Future<String> findOrCreatePerson(String name, {required String currency, required List<Account> existing}) async {
    String key(String v) => TextUtil.removeDiacritics(v).toLowerCase().trim();
    final hit = existing.where((a) => a.isPerson && !a.archived && key(a.name) == key(name)).firstOrNull;
    if (hit != null) return hit.id;
    return saveAccount(newPerson(name: name.trim(), currency: currency, sortOrder: existing.length));
  }

  /// Records money moving between you and a person. [gave] = money left your [ownAccountId]
  /// (lending, or paying back what you owe); otherwise money came in (borrowing, or being repaid).
  Future<String> recordDebtMove({
    required Account person,
    required String ownAccountId,
    required bool gave,
    required int amountMinor,
    required DateTime occurredAt,
    String? note,
  }) =>
      saveTransaction(
        Txn(
          id: '',
          type: TxType.transfer,
          amountMinor: amountMinor,
          currency: person.currency,
          amountBaseMinor: amountMinor,
          accountId: gave ? ownAccountId : person.id,
          toAccountId: gave ? person.id : ownAccountId,
          occurredAt: occurredAt,
          note: (note == null || note.trim().isEmpty) ? null : note.trim(),
        ),
        learnCategory: false,
      );

  // ---------- Categories ----------

  Stream<List<Category>> watchCategories() => col('categories').orderBy('sortOrder').snapshots().map(
        (s) => s.docs.map(Category.fromDoc).toList(),
      );

  Future<String> saveCategory(Category c) async {
    if (c.id.isEmpty) {
      final ref = await col('categories').add(c.toMap());
      return ref.id;
    }
    await col('categories').doc(c.id).set(c.toMap(), SetOptions(merge: true));
    return c.id;
  }

  // ---------- Transactions ----------

  Query<Map<String, dynamic>> get _txByDate => col('transactions').orderBy('occurredAt', descending: true);

  Stream<List<Txn>> watchTransactionsBetween(DateTime start, DateTime end) => _txByDate
      .where('occurredAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
      .where('occurredAt', isLessThan: Timestamp.fromDate(end))
      .snapshots()
      .map((s) => s.docs.map(Txn.fromDoc).toList());

  Stream<List<Txn>> watchRecentTransactions(int limit) =>
      _txByDate.limit(limit).snapshots().map((s) => s.docs.map(Txn.fromDoc).toList());

  Stream<Txn?> watchTransaction(String id) =>
      col('transactions').doc(id).snapshots().map((s) => s.exists ? Txn.fromDoc(s) : null);

  Stream<List<Txn>> watchSplitGroup(String groupId) => col('transactions')
      .where('splitGroupId', isEqualTo: groupId)
      .snapshots()
      .map((s) => s.docs.map(Txn.fromDoc).toList());

  /// Up to [limit] most recent transactions; used for search, export and reports.
  Future<List<Txn>> fetchTransactions({int limit = 5000, DateTime? since}) async {
    Query<Map<String, dynamic>> q = _txByDate;
    if (since != null) q = q.where('occurredAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since));
    final s = await q.limit(limit).get();
    return s.docs.map(Txn.fromDoc).toList();
  }

  String newTransactionId() => col('transactions').doc().id;

  /// Saves a transaction. When [learnCategory] is set, remembers merchant -> category (F-AI-1).
  Future<String> saveTransaction(Txn t, {bool learnCategory = true}) async {
    final batch = db.batch();
    final id = _stageTransaction(batch, t, learnCategory: learnCategory);
    await batch.commit();
    return id;
  }

  /// Saves several transactions atomically (receipt splits, screenshot imports, CSV import).
  Future<List<String>> saveTransactions(List<Txn> list, {bool learnCategory = true, String? receiptId}) async {
    final ids = <String>[];
    // Firestore batches are limited to 500 writes; each tx may also write a rule.
    for (var i = 0; i < list.length; i += 200) {
      final batch = db.batch();
      for (final t in list.skip(i).take(200)) {
        ids.add(_stageTransaction(batch, t, learnCategory: learnCategory));
      }
      if (receiptId != null && i + 200 >= list.length) {
        batch.update(col('receipts').doc(receiptId), {
          'status': 'confirmed',
          'transactionIds': ids,
          'confirmedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
    return ids;
  }

  String _stageTransaction(WriteBatch batch, Txn t, {required bool learnCategory}) {
    final ref = t.id.isEmpty ? col('transactions').doc() : col('transactions').doc(t.id);
    final key = TextUtil.normalizeMerchant(t.merchant);
    final data = t.toMap(merchantNormalized: key)..['updatedAt'] = FieldValue.serverTimestamp();
    if (t.id.isEmpty) data['createdAt'] = FieldValue.serverTimestamp();
    batch.set(ref, data, SetOptions(merge: t.id.isNotEmpty));
    if (learnCategory && key != null && t.categoryId != null && t.type != TxType.transfer) {
      batch.set(col('merchantRules').doc(key), {
        'categoryId': t.categoryId,
        'merchant': t.merchant,
        'hits': FieldValue.increment(1),
        'lastUsedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
    return ref.id;
  }

  Future<void> deleteTransaction(String id) => col('transactions').doc(id).delete();

  Future<void> deleteTransactions(Iterable<String> ids) async {
    final batch = db.batch();
    for (final id in ids) {
      batch.delete(col('transactions').doc(id));
    }
    await batch.commit();
  }

  // ---------- Stats ----------

  Stream<List<MonthlyStats>> watchMonthlyStats(String fromMonth, String toMonth) => col('monthlyStats')
      .where('month', isGreaterThanOrEqualTo: fromMonth)
      .where('month', isLessThanOrEqualTo: toMonth)
      .snapshots()
      .map((s) => s.docs.map(MonthlyStats.fromDoc).toList());

  // ---------- Budgets & goals ----------

  Stream<List<Budget>> watchBudgets() => col('budgets').snapshots().map((s) => s.docs.map(Budget.fromDoc).toList());

  /// One budget per category: the doc id is the category id.
  Future<void> saveBudget(Budget b) => col('budgets').doc(b.categoryId).set(b.toMap());

  Future<void> deleteBudget(String id) => col('budgets').doc(id).delete();

  Stream<List<Goal>> watchGoals() => col('goals').snapshots().map((s) => s.docs.map(Goal.fromDoc).toList());

  Future<void> saveGoal(Goal g) =>
      g.id.isEmpty ? col('goals').add(g.toMap()) : col('goals').doc(g.id).set(g.toMap());

  Future<void> deleteGoal(String id) => col('goals').doc(id).delete();

  // ---------- Recurring & merchant rules ----------

  Stream<List<RecurringRule>> watchRecurringRules() =>
      col('recurringRules').orderBy('nextExpectedAt').snapshots().map((s) => s.docs.map(RecurringRule.fromDoc).toList());

  Future<void> saveRecurringRule(RecurringRule r) {
    final data = r.toMap(merchantNormalized: TextUtil.normalizeMerchant(r.merchant));
    return r.id.isEmpty ? col('recurringRules').add(data) : col('recurringRules').doc(r.id).set(data, SetOptions(merge: true));
  }

  Future<void> deleteRecurringRule(String id) => col('recurringRules').doc(id).delete();

  Stream<List<MerchantRule>> watchMerchantRules() =>
      col('merchantRules').snapshots().map((s) => s.docs.map(MerchantRule.fromDoc).toList());

  Future<void> deleteMerchantRule(String key) => col('merchantRules').doc(key).delete();

  // ---------- Receipts ----------

  String newReceiptId() => col('receipts').doc().id;

  Future<void> createReceipt(String id, {required String storagePath, List<String> extraPaths = const [], required String kind}) =>
      col('receipts').doc(id).set({
        'storagePath': storagePath,
        'extraPaths': extraPaths,
        'status': 'uploaded',
        'kind': kind,
        'createdAt': FieldValue.serverTimestamp(),
      });

  Stream<Map<String, dynamic>?> watchReceipt(String id) => col('receipts').doc(id).snapshots().map((s) => s.data());

  /// Captures not yet confirmed or discarded, newest first (so none get lost if the user leaves review).
  Stream<List<({String id, String status, String kind, DateTime createdAt})>> watchPendingReceipts() => col('receipts')
      .where('status', whereIn: const ['uploaded', 'processing', 'extracted', 'failed'])
      .snapshots()
      .map((s) => s.docs
          .map((d) => (
                id: d.id,
                status: d.data()['status'] as String? ?? 'uploaded',
                kind: d.data()['kind'] as String? ?? 'receipt',
                createdAt: (d.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
              ))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  Future<void> discardReceipt(String id) => col('receipts').doc(id).update({'status': 'discarded'});

  Future<String?> receiptStoragePath(String id) async =>
      (await col('receipts').doc(id).get()).data()?['storagePath'] as String?;

  Future<List<Map<String, dynamic>>> fetchReceipts() async =>
      (await col('receipts').get()).docs.map((d) => {'id': d.id, ...d.data()}).toList();

  // ---------- Insights & chat ----------

  Stream<List<Insight>> watchInsights({int limit = 50}) => col('insights')
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(Insight.fromDoc).toList());

  Future<void> rateInsight(String id, int rating) => col('insights').doc(id).update({'rating': rating});

  Future<void> markInsightRead(String id) => col('insights').doc(id).update({'readAt': FieldValue.serverTimestamp()});

  Stream<List<({String id, String title, DateTime updatedAt})>> watchChats() => col('chats')
      .orderBy('updatedAt', descending: true)
      .limit(30)
      .snapshots()
      .map((s) => s.docs
          .map((d) => (
                id: d.id,
                title: d.data()['title'] as String? ?? '…',
                updatedAt: (d.data()['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
              ))
          .toList());

  Stream<List<ChatMessage>> watchChatMessages(String chatId) => col('chats')
      .doc(chatId)
      .collection('messages')
      .orderBy('createdAt')
      .snapshots()
      .map((s) => s.docs.map(ChatMessage.fromDoc).toList());

  Future<void> deleteChat(String chatId) async {
    final msgs = await col('chats').doc(chatId).collection('messages').get();
    final batch = db.batch();
    for (final m in msgs.docs) {
      batch.delete(m.reference);
    }
    batch.delete(col('chats').doc(chatId));
    await batch.commit();
  }

  // ---------- Export ----------

  /// Everything the user owns, as plain JSON-friendly maps (F-DAT-1).
  Future<Map<String, List<Map<String, dynamic>>>> exportAll() async {
    const names = ['accounts', 'categories', 'transactions', 'budgets', 'goals', 'recurringRules', 'merchantRules', 'receipts', 'insights', 'monthlyStats'];
    final out = <String, List<Map<String, dynamic>>>{};
    for (final n in names) {
      final s = await col(n).get();
      out[n] = s.docs.map((d) => {'id': d.id, ..._jsonable(d.data())}).toList();
    }
    final profile = await userDoc.get();
    out['profile'] = [_jsonable(profile.data() ?? {})..remove('fcmTokens')];
    return out;
  }

  static Map<String, dynamic> _jsonable(Map<String, dynamic> m) => m.map((k, v) => MapEntry(k, _jsonValue(v)));

  static Object? _jsonValue(Object? v) => switch (v) {
        Timestamp t => t.toDate().toUtc().toIso8601String(),
        Map m => _jsonable(Map<String, dynamic>.from(m)),
        List l => l.map(_jsonValue).toList(),
        FieldValue _ => null,
        _ => v,
      };
}
