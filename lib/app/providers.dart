import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/dates.dart';
import '../data/ai_service.dart';
import '../data/ledger_repository.dart';
import '../data/models.dart';
import 'env.dart';

// ---------- Infrastructure ----------

final sharedPrefsProvider = Provider<SharedPreferences>((_) => throw UnimplementedError('overridden in main'));

final firestoreProvider = Provider<FirebaseFirestore>((_) => FirebaseFirestore.instance);
final authProvider = Provider<FirebaseAuth>((_) => FirebaseAuth.instance);
final functionsProvider = Provider<FirebaseFunctions>((_) => FirebaseFunctions.instanceFor(region: Env.functionsRegion));
final storageProvider = Provider<FirebaseStorage>((_) => FirebaseStorage.instance);

final authStateProvider = StreamProvider<User?>((ref) => ref.watch(authProvider).authStateChanges());

/// The signed-in user's repository. Only read below the auth gate.
final repoProvider = Provider<LedgerRepository>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) throw StateError('Not signed in');
  return LedgerRepository(ref.watch(firestoreProvider), user.uid);
});

final aiServiceProvider = Provider<AiService>(
  (ref) => AiService(ref.watch(functionsProvider), ref.watch(storageProvider), ref.watch(repoProvider)),
);

// ---------- Local settings ----------

class SettingsState {
  const SettingsState({this.locale, this.themeMode = ThemeMode.system, this.appLock = false, this.hideAmounts = false});
  final Locale? locale; // null = follow device
  final ThemeMode themeMode;
  final bool appLock;
  final bool hideAmounts;

  SettingsState copyWith({Locale? locale, bool clearLocale = false, ThemeMode? themeMode, bool? appLock, bool? hideAmounts}) =>
      SettingsState(
        locale: clearLocale ? null : (locale ?? this.locale),
        themeMode: themeMode ?? this.themeMode,
        appLock: appLock ?? this.appLock,
        hideAmounts: hideAmounts ?? this.hideAmounts,
      );
}

class SettingsNotifier extends Notifier<SettingsState> {
  SharedPreferences get _p => ref.read(sharedPrefsProvider);

  @override
  SettingsState build() {
    final p = ref.watch(sharedPrefsProvider);
    final lang = p.getString('locale');
    return SettingsState(
      locale: lang == null ? null : Locale(lang),
      themeMode: ThemeMode.values[p.getInt('themeMode') ?? 0],
      appLock: p.getBool('appLock') ?? false,
      hideAmounts: p.getBool('hideAmounts') ?? false,
    );
  }

  Future<void> setLocale(Locale? l) async {
    l == null ? await _p.remove('locale') : await _p.setString('locale', l.languageCode);
    state = state.copyWith(locale: l, clearLocale: l == null);
  }

  Future<void> setThemeMode(ThemeMode m) async {
    await _p.setInt('themeMode', m.index);
    state = state.copyWith(themeMode: m);
  }

  Future<void> setAppLock(bool v) async {
    await _p.setBool('appLock', v);
    state = state.copyWith(appLock: v);
  }

  Future<void> setHideAmounts(bool v) async {
    await _p.setBool('hideAmounts', v);
    state = state.copyWith(hideAmounts: v);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(SettingsNotifier.new);

// ---------- Ledger data ----------

final profileProvider = StreamProvider<UserProfile>((ref) => ref.watch(repoProvider).watchProfile());

final baseCurrencyProvider = Provider<String>((ref) => ref.watch(profileProvider).value?.baseCurrency ?? 'VND');

final accountsProvider = StreamProvider<List<Account>>((ref) => ref.watch(repoProvider).watchAccounts());

final activeAccountsProvider = Provider<List<Account>>(
  (ref) => (ref.watch(accountsProvider).value ?? const <Account>[]).where((a) => !a.archived).toList(),
);

final accountMapProvider = Provider<Map<String, Account>>(
  (ref) => {for (final a in ref.watch(accountsProvider).value ?? const <Account>[]) a.id: a},
);

final categoriesProvider = StreamProvider<List<Category>>((ref) => ref.watch(repoProvider).watchCategories());

final categoryMapProvider = Provider<Map<String, Category>>(
  (ref) => {for (final c in ref.watch(categoriesProvider).value ?? const <Category>[]) c.id: c},
);

final budgetsProvider = StreamProvider<List<Budget>>((ref) => ref.watch(repoProvider).watchBudgets());
final goalsProvider = StreamProvider<List<Goal>>((ref) => ref.watch(repoProvider).watchGoals());
final recurringRulesProvider = StreamProvider<List<RecurringRule>>((ref) => ref.watch(repoProvider).watchRecurringRules());
final merchantRulesProvider = StreamProvider<List<MerchantRule>>((ref) => ref.watch(repoProvider).watchMerchantRules());
final insightsProvider = StreamProvider<List<Insight>>((ref) => ref.watch(repoProvider).watchInsights());

final unreadInsightsProvider = Provider<int>(
  (ref) => (ref.watch(insightsProvider).value ?? const <Insight>[]).where((i) => i.readAt == null).length,
);

/// Month shown on the dashboard / transaction list ("yyyy-MM").
final selectedMonthProvider = StateProvider<String>((_) => Dates.monthKey(DateTime.now()));

final monthTransactionsProvider = StreamProvider.family<List<Txn>, String>((ref, month) {
  return ref.watch(repoProvider).watchTransactionsBetween(Dates.monthStart(month), Dates.monthEnd(month));
});

final recentTransactionsProvider = StreamProvider<List<Txn>>((ref) => ref.watch(repoProvider).watchRecentTransactions(6));

final transactionProvider = StreamProvider.family<Txn?, String>((ref, id) => ref.watch(repoProvider).watchTransaction(id));

/// Monthly stats for the 12 months ending at [month], oldest first, gaps filled with zeros.
final statsWindowProvider = StreamProvider.family<List<MonthlyStats>, String>((ref, month) {
  final from = Dates.addMonths(month, -11);
  return ref.watch(repoProvider).watchMonthlyStats(from, month).map((rows) {
    final byMonth = {for (final r in rows) r.month: r};
    return [for (var i = 0; i < 12; i++) byMonth[Dates.addMonths(from, i)] ?? MonthlyStats(month: Dates.addMonths(from, i))];
  });
});

final pendingReceiptsProvider = StreamProvider((ref) => ref.watch(repoProvider).watchPendingReceipts());

final chatsProvider = StreamProvider((ref) => ref.watch(repoProvider).watchChats());

final chatMessagesProvider = StreamProvider.family<List<ChatMessage>, String>(
  (ref, chatId) => ref.watch(repoProvider).watchChatMessages(chatId),
);

/// Net worth in base currency: sum of non-archived base-currency account balances.
final netWorthProvider = Provider<int>((ref) {
  final base = ref.watch(baseCurrencyProvider);
  return ref.watch(activeAccountsProvider).where((a) => a.currency == base).fold(0, (s, a) => s + a.balance);
});
