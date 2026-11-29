import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mefinon/data/ledger_repository.dart';
import 'package:mefinon/data/models.dart';

void main() {
  late FakeFirebaseFirestore db;
  late LedgerRepository repo;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = LedgerRepository(db, 'u1');
  });

  test('onboard seeds profile, categories and accounts', () async {
    await repo.onboard(
      baseCurrency: 'VND',
      locale: 'vi-VN',
      timezone: 'Asia/Ho_Chi_Minh',
      displayName: 'Owner',
      accounts: [(name: 'Tiền mặt', type: AccountType.cash, openingMinor: 500000), (name: 'Thẻ', type: AccountType.creditCard, openingMinor: -2000000)],
    );
    final profile = await repo.watchProfile().first;
    expect(profile.onboarded, isTrue);
    expect(profile.baseCurrency, 'VND');
    final cats = await repo.watchCategories().first;
    expect(cats.where((c) => c.kind == CategoryKind.expense).first.name, 'Ăn uống');
    expect(cats.any((c) => c.kind == CategoryKind.income), isTrue);
    final accounts = await repo.watchAccounts().first;
    expect(accounts.map((a) => a.name), ['Tiền mặt', 'Thẻ']);
    expect(accounts.last.balance, -2000000); // falls back to opening until the trigger runs
    expect(accounts.last.type, AccountType.creditCard);
  });

  test('saving a categorized transaction learns the merchant rule', () async {
    final id = await repo.saveTransaction(Txn(
      id: '',
      type: TxType.expense,
      amountMinor: 45000,
      currency: 'VND',
      amountBaseMinor: 45000,
      accountId: 'cash',
      occurredAt: DateTime(2026, 11, 29, 8),
      categoryId: 'food',
      merchant: 'Highlands Coffee',
      source: TxSource.quickAdd,
    ));
    final saved = await repo.watchTransaction(id).first;
    expect(saved!.amountMinor, 45000);
    expect(saved.source, TxSource.quickAdd);
    final doc = await db.doc('users/u1/transactions/$id').get();
    expect(doc.data()!['merchantNormalized'], 'highlands-coffee');
    expect(doc.data()!['source'], 'quick_add');
    final rule = await db.doc('users/u1/merchantRules/highlands-coffee').get();
    expect(rule.data()!['categoryId'], 'food');
  });

  test('saveTransactions confirms the receipt and records ids', () async {
    await repo.createReceipt('r1', storagePath: 'users/u1/receipts/r1.jpg', kind: 'screenshot');
    final ids = await repo.saveTransactions([
      for (final amount in [1000, 2000])
        Txn(id: '', type: TxType.expense, amountMinor: amount, currency: 'VND', amountBaseMinor: amount, accountId: 'momo', occurredAt: DateTime(2026, 11, 1), source: TxSource.screenshot, receiptId: 'r1'),
    ], receiptId: 'r1');
    expect(ids.length, 2);
    final r = await db.doc('users/u1/receipts/r1').get();
    expect(r.data()!['status'], 'confirmed');
    expect(r.data()!['transactionIds'], ids);
  });

  test('transactions in month range, newest first', () async {
    for (final d in [DateTime(2026, 10, 31, 23), DateTime(2026, 11, 1), DateTime(2026, 11, 30, 23), DateTime(2026, 12, 1)]) {
      await repo.saveTransaction(Txn(id: '', type: TxType.expense, amountMinor: 1, currency: 'VND', amountBaseMinor: 1, accountId: 'c', occurredAt: d), learnCategory: false);
    }
    final nov = await repo.watchTransactionsBetween(DateTime(2026, 11), DateTime(2026, 12)).first;
    expect(nov.map((t) => t.occurredAt), [DateTime(2026, 11, 30, 23), DateTime(2026, 11, 1)]);
  });

  test('budget doc id is the category id (one budget per category)', () async {
    await repo.saveBudget(const Budget(id: 'food', categoryId: 'food', amountMinor: 3000000));
    await repo.saveBudget(const Budget(id: 'food', categoryId: 'food', amountMinor: 4000000));
    final budgets = await repo.watchBudgets().first;
    expect(budgets.length, 1);
    expect(budgets.single.amountMinor, 4000000);
  });

  test('export contains every collection and strips push tokens', () async {
    await repo.onboard(baseCurrency: 'VND', locale: 'en-US', timezone: 'Asia/Ho_Chi_Minh', displayName: null, accounts: [(name: 'Cash', type: AccountType.cash, openingMinor: 0)]);
    await repo.addFcmToken('secret-token');
    final out = await repo.exportAll();
    expect(out.keys, containsAll(['accounts', 'categories', 'transactions', 'profile']));
    expect(out['profile']!.single.containsKey('fcmTokens'), isFalse);
    expect(out['profile']!.single['createdAt'], isA<String?>());
  });

  test('pending receipts exclude confirmed and discarded captures', () async {
    for (final (id, status) in [('a', 'extracted'), ('b', 'confirmed'), ('c', 'failed'), ('d', 'discarded'), ('e', 'uploaded')]) {
      await db.doc('users/u1/receipts/$id').set({'status': status, 'kind': 'receipt', 'storagePath': 'p'});
    }
    final pending = await repo.watchPendingReceipts().first;
    expect(pending.map((r) => r.id).toSet(), {'a', 'c', 'e'});
  });

  group('debts', () {
    test('findOrCreatePerson reuses a person ignoring case and accents', () async {
      final id = await repo.findOrCreatePerson('Đức', currency: 'VND', existing: const []);
      final accounts = await repo.watchAccounts().first;
      expect(accounts.single.type, AccountType.person);
      expect(await repo.findOrCreatePerson('duc ', currency: 'VND', existing: accounts), id);
      expect((await repo.watchAccounts().first).length, 1);
    });

    test('recordDebtMove: giving goes to the person, receiving comes from them', () async {
      final namId = await repo.saveAccount(newPerson(name: 'Nam', currency: 'VND'));
      final nam = (await repo.watchAccounts().first).single;
      await repo.recordDebtMove(person: nam, ownAccountId: 'cash', gave: true, amountMinor: 500000, occurredAt: DateTime(2026, 11, 1));
      await repo.recordDebtMove(person: nam, ownAccountId: 'cash', gave: false, amountMinor: 200000, occurredAt: DateTime(2026, 11, 2), note: ' trả 1 phần ');
      final txns = (await db.collection('users/u1/transactions').orderBy('occurredAt').get()).docs.map((d) => d.data()).toList();
      expect(txns[0]['type'], 'transfer');
      expect([txns[0]['accountId'], txns[0]['toAccountId']], ['cash', namId]);
      expect([txns[1]['accountId'], txns[1]['toAccountId']], [namId, 'cash']);
      expect(txns[1]['note'], 'trả 1 phần');
      expect(txns[0]['categoryId'], isNull);
    });

    test('person round-trips with due date; totals split owed vs owing', () async {
      final due = DateTime(2026, 12, 24, 12);
      await repo.saveAccount(newPerson(name: 'Nam', currency: 'VND', openingBalanceMinor: 500000, dueAt: due));
      await repo.saveAccount(newPerson(name: 'Mai', currency: 'VND', openingBalanceMinor: -2000000));
      await repo.saveAccount(newPerson(name: 'Usd', currency: 'USD', openingBalanceMinor: 1000));
      final accounts = await repo.watchAccounts().first;
      final nam = accounts.firstWhere((a) => a.name == 'Nam');
      expect(nam.dueAt, due);
      expect(nam.isPerson && !nam.type.isLiquid && !nam.type.isOwn, isTrue);
      final t = debtTotals(accounts, 'VND');
      expect(t.owedToMe, 500000);
      expect(t.iOwe, 2000000);
      // Clearing the due date writes null.
      await repo.saveAccount(nam.copyWith(clearDueAt: true));
      expect((await repo.watchAccounts().first).firstWhere((a) => a.name == 'Nam').dueAt, isNull);
    });

    test('draft carries a new person from quick add', () {
      final d = Draft.fromMap({'type': 'transfer', 'amountMinor': 500000, 'currency': 'VND', 'occurredAt': '2026-11-29T01:00:00Z', 'accountId': null, 'toAccountId': 'cash', 'newPerson': {'name': 'Mai', 'side': 'from'}});
      expect(d.newPersonName, 'Mai');
      expect(d.newPersonIsSource, isTrue);
      expect(Draft.fromMap({'type': 'expense', 'amountMinor': 1, 'currency': 'VND', 'occurredAt': '2026-11-29T01:00:00Z'}).newPersonName, isNull);
    });
  });
}
