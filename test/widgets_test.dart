import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mefinon/app/providers.dart';
import 'package:mefinon/data/ledger_repository.dart';
import 'package:mefinon/data/models.dart';
import 'package:mefinon/features/accounts/accounts_screen.dart';
import 'package:mefinon/features/categories/categories_screen.dart';
import 'package:mefinon/features/dashboard/dashboard_screen.dart';
import 'package:mefinon/features/debts/debts_screen.dart';
import 'package:mefinon/features/insights/ask_screen.dart';
import 'package:mefinon/features/insights/insights_screen.dart';
import 'package:mefinon/features/onboarding/onboarding_screen.dart';
import 'package:mefinon/features/plan/plan_screen.dart';
import 'package:mefinon/features/reports/reports_screen.dart';
import 'package:mefinon/features/settings/import_screen.dart';
import 'package:mefinon/features/settings/rules_screens.dart';
import 'package:mefinon/features/settings/settings_screen.dart';
import 'package:mefinon/features/transactions/edit_transaction_screen.dart';
import 'package:mefinon/features/transactions/transaction_detail_screen.dart';
import 'package:mefinon/features/transactions/transactions_screen.dart';
import 'package:mefinon/l10n/strings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Renders every screen against seeded fake data in both languages, failing on any
/// layout/render exception (overflows, unbounded constraints, null errors).
void main() {
  late FakeFirebaseFirestore db;
  late LedgerRepository repo;
  late SharedPreferences prefs;
  late String namId;
  final month = DateTime.now();

  setUpAll(() async {
    await initializeDateFormatting('vi');
    await initializeDateFormatting('en');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = FakeFirebaseFirestore();
    repo = LedgerRepository(db, 'u1');
    await repo.onboard(
      baseCurrency: 'VND',
      locale: 'vi-VN',
      timezone: 'Asia/Ho_Chi_Minh',
      displayName: 'Owner',
      accounts: [
        (name: 'Tiền mặt', type: AccountType.cash, openingMinor: 1500000),
        (name: 'Vietcombank với tên rất dài để kiểm tra tràn chữ', type: AccountType.bank, openingMinor: 25000000),
        (name: 'Thẻ', type: AccountType.creditCard, openingMinor: -3000000),
      ],
    );
    final accounts = await repo.watchAccounts().first;
    final ids = [for (var i = 0; i < 12; i++) i];
    for (final i in ids) {
      await repo.saveTransaction(Txn(
        id: '',
        type: i == 0 ? TxType.income : (i == 1 ? TxType.transfer : TxType.expense),
        amountMinor: 45000 * (i + 1),
        currency: 'VND',
        amountBaseMinor: 45000 * (i + 1),
        accountId: accounts[i % 2].id,
        toAccountId: i == 1 ? accounts[2].id : null,
        categoryId: i == 0 ? 'salary' : (i == 1 ? null : ['food', 'transport', 'shopping'][i % 3]),
        merchant: i.isEven ? 'Highlands Coffee Nguyễn Huệ Quận 1 chi nhánh rất dài' : null,
        note: i == 3 ? 'ghi chú' : null,
        tags: i == 4 ? const ['work'] : const [],
        occurredAt: DateTime(month.year, month.month, 1 + (i % 20), 9 + i),
        lineItems: i == 2 ? const [LineItem(name: 'Phin sữa đá', qty: 2, unitPriceMinor: 45000, totalMinor: 90000)] : const [],
        source: i == 2 ? TxSource.receipt : TxSource.manual,
      ));
    }
    final key = '${month.year}-${month.month.toString().padLeft(2, '0')}';
    await db.doc('users/u1/monthlyStats/$key').set({
      'month': key,
      'incomeMinor': 25000000,
      'expenseMinor': 7800000,
      'txCount': 12,
      'byCategory': {'food': 3000000, 'transport': 1200000, 'shopping': 2600000, 'bills': 500000, 'health': 200000, 'family': 150000, 'travel': 100000, '_none': 50000},
    });
    await repo.saveBudget(const Budget(id: 'food', categoryId: 'food', amountMinor: 3500000));
    await repo.saveBudget(const Budget(id: 'shopping', categoryId: 'shopping', amountMinor: 2000000));
    await repo.saveGoal(Goal(id: '', name: 'Quỹ khẩn cấp', targetMinor: 50000000, savedMinor: 12000000, targetDate: DateTime(month.year + 1, 6)));
    await db.collection('users/u1/insights').add({
      'kind': 'digest',
      'title': 'Tuần này bạn chi ít hơn 12%',
      'body': '# Tóm tắt\n- **Ăn uống**: 1.200.000 ₫\n- Dự báo cuối tháng: 9.800.000 ₫',
      'createdAt': Timestamp.now(),
      'data': <String, dynamic>{},
    });
    await db.collection('users/u1/insights').add({
      'kind': 'anomaly',
      'title': 'Unusual expense',
      'body': 'Highlands 900.000 ₫',
      'createdAt': Timestamp.now(),
      'data': {'txId': 'x'},
    });
    await repo.saveRecurringRule(RecurringRule(id: '', merchant: 'Netflix', amountMinor: 260000, cadence: Cadence.monthly, nextExpectedAt: DateTime.now().add(const Duration(days: 3))));
    await db.doc('users/u1/merchantRules/highlands-coffee').set({'categoryId': 'food', 'merchant': 'Highlands Coffee', 'hits': 4});
    // Debts: Nam owes 500k (overdue), I owe a long-named person 2tr, Lan is settled.
    namId = await repo.saveAccount(newPerson(name: 'Nam', currency: 'VND', openingBalanceMinor: 500000, dueAt: DateTime.now().subtract(const Duration(days: 3))));
    await repo.saveAccount(newPerson(name: 'Chị Nguyễn Thị Minh Khai với tên rất dài', currency: 'VND', openingBalanceMinor: -2000000, dueAt: DateTime.now().add(const Duration(days: 20))));
    await repo.saveAccount(newPerson(name: 'Lan', currency: 'VND'));
    await repo.recordDebtMove(person: (await repo.watchAccounts().first).firstWhere((a) => a.id == namId), ownAccountId: accounts.first.id, gave: true, amountMinor: 300000, occurredAt: DateTime.now());
  });

  Future<void> pump(WidgetTester tester, Widget screen, {Locale locale = const Locale('vi')}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        repoProvider.overrideWithValue(repo),
        authStateProvider.overrideWith((ref) => Stream<User?>.value(null)),
      ],
      child: MaterialApp(
        locale: locale,
        supportedLocales: S.supportedLocales,
        localizationsDelegates: const [S.delegate, GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        home: screen,
      ),
    ));
    // Let Firestore streams deliver, without pumpAndSettle (progress indicators animate forever).
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final screens = <String, Widget Function()>{
    'dashboard': () => const DashboardScreen(),
    'transactions': () => const TransactionsScreen(),
    'plan': () => const PlanScreen(),
    'settings': () => const SettingsScreen(),
    'accounts': () => const AccountsScreen(),
    'categories': () => const CategoriesScreen(),
    'reports': () => const ReportsScreen(),
    'insights': () => const InsightsScreen(),
    'ask': () => const AskScreen(),
    'recurring': () => const RecurringScreen(),
    'merchant rules': () => const MerchantRulesScreen(),
    'import': () => const ImportScreen(),
    'new transaction': () => const EditTransactionScreen(),
    'onboarding': () => const OnboardingScreen(),
    'debts': () => const DebtsScreen(),
    'debt detail': () => DebtDetailScreen(personId: namId),
  };

  for (final locale in const [Locale('vi'), Locale('en')]) {
    for (final e in screens.entries) {
      testWidgets('${e.key} renders (${locale.languageCode})', (tester) async {
        await pump(tester, e.value(), locale: locale);
        expect(tester.takeException(), isNull);
        expect(find.byType(Scaffold), findsWidgets);
      });
    }
  }

  testWidgets('transaction detail and edit render for a saved receipt transaction', (tester) async {
    final t = (await repo.fetchTransactions()).firstWhere((t) => t.lineItems.isNotEmpty);
    await pump(tester, TransactionDetailScreen(transactionId: t.id));
    expect(tester.takeException(), isNull);
    expect(find.text('Phin sữa đá'), findsOneWidget);
    await pump(tester, EditTransactionScreen(transactionId: t.id));
    expect(tester.takeException(), isNull);
    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('dashboard shows net worth and budgets', (tester) async {
    await pump(tester, const DashboardScreen());
    // 1.5tr + 25tr - 3tr opening balances, + 500k owed to me - 2tr I owe (no trigger in tests)
    expect(find.textContaining('22.000.000'), findsWidgets);
    expect(find.text('Ngân sách'), findsOneWidget);
  });

  testWidgets('manual add saves a transaction', (tester) async {
    await pump(tester, const EditTransactionScreen(), locale: const Locale('en'));
    await tester.enterText(find.byType(TextField).first, '45k');
    await tester.pump();
    await tester.tap(find.text('Save'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    final all = await repo.fetchTransactions();
    expect(all.where((t) => t.amountMinor == 45000 && t.categoryId == null && t.source == TxSource.manual).length, greaterThanOrEqualTo(1));
  });

  testWidgets('debts list shows totals and who owes whom', (tester) async {
    await pump(tester, const DebtsScreen(), locale: const Locale('en'));
    expect(find.text('Owed to you'), findsOneWidget);
    expect(find.text('Nam'), findsOneWidget);
    expect(find.textContaining('Overdue'), findsOneWidget);
    expect(find.text('Settled'), findsWidgets);
  });

  testWidgets('dashboard shows the debts card and hides people from account chips', (tester) async {
    await pump(tester, const DashboardScreen(), locale: const Locale('en'));
    expect(find.text('Owed to you'), findsOneWidget);
    expect(find.text('You owe'), findsOneWidget);
    expect(find.textContaining('Nam  '), findsNothing);
  });

  testWidgets('an archived person stays reachable and can be unarchived', (tester) async {
    await repo.saveAccount((await repo.watchAccounts().first).firstWhere((a) => a.id == namId).copyWith(archived: true));
    await pump(tester, const DebtsScreen(), locale: const Locale('en'));
    expect(find.text('Archived'), findsOneWidget);
    expect(find.text('Nam'), findsOneWidget);

    await pump(tester, DebtDetailScreen(personId: namId), locale: const Locale('en'));
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unarchive'));
    await tester.pumpAndSettle();
    expect((await repo.watchAccounts().first).firstWhere((a) => a.id == namId).archived, isFalse);
  });

  testWidgets('settle up records a repayment transfer from the person', (tester) async {
    await pump(tester, DebtDetailScreen(personId: namId), locale: const Locale('en'));
    await tester.tap(find.text('Settle up'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    final txns = await db.collection('users/u1/transactions').where('accountId', isEqualTo: namId).get();
    expect(txns.docs.single.data()['type'], 'transfer');
    // Fake Firestore has no balance trigger: the sheet pre-fills the cached balance (opening 500k).
    expect(txns.docs.single.data()['amountMinor'], 500000);
  });
}
