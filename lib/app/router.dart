import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/models.dart';
import '../features/accounts/accounts_screen.dart';
import '../features/auth/sign_in_screen.dart';
import '../features/capture/quick_add_screen.dart';
import '../features/capture/review_screen.dart';
import '../features/categories/categories_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/debts/debts_screen.dart';
import '../features/insights/ask_screen.dart';
import '../features/insights/insights_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/plan/plan_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/settings/import_screen.dart';
import '../features/settings/rules_screens.dart';
import '../features/settings/settings_screen.dart';
import '../features/transactions/edit_transaction_screen.dart';
import '../features/transactions/transaction_detail_screen.dart';
import '../features/transactions/transactions_screen.dart';
import 'providers.dart';
import 'shell.dart';

/// Auth/onboarding state the router redirects on.
enum Gate { loading, signedOut, needsOnboarding, ready }

final gateProvider = Provider<Gate>((ref) {
  final auth = ref.watch(authStateProvider);
  if (auth.isLoading) return Gate.loading;
  if (auth.value == null) return Gate.signedOut;
  final profile = ref.watch(profileProvider);
  if (profile.isLoading && !profile.hasValue) return Gate.loading;
  return (profile.value?.onboarded ?? false) ? Gate.ready : Gate.needsOnboarding;
});

final _rootKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<Gate>(ref.read(gateProvider));
  ref.listen(gateProvider, (_, next) => refresh.value = next);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/home',
    refreshListenable: refresh,
    redirect: (context, state) {
      final gate = refresh.value;
      final loc = state.matchedLocation;
      switch (gate) {
        case Gate.loading:
          return loc == '/splash' ? null : '/splash';
        case Gate.signedOut:
          return loc == '/signin' ? null : '/signin';
        case Gate.needsOnboarding:
          return loc == '/onboarding' ? null : '/onboarding';
        case Gate.ready:
          return (loc == '/splash' || loc == '/signin' || loc == '/onboarding') ? '/home' : null;
      }
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const Scaffold(body: Center(child: CircularProgressIndicator()))),
      GoRoute(path: '/signin', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, _) => const DashboardScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/transactions', builder: (_, _) => const TransactionsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/plan', builder: (_, _) => const PlanScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/more', builder: (_, _) => const SettingsScreen())]),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/transactions/:id',
        builder: (_, s) => TransactionDetailScreen(transactionId: s.pathParameters['id']!),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/edit',
        builder: (_, s) => EditTransactionScreen(
          transactionId: s.uri.queryParameters['id'],
          initialType: TxType.values.where((t) => t.name == s.uri.queryParameters['type']).firstOrNull,
        ),
      ),
      GoRoute(parentNavigatorKey: _rootKey, path: '/review/:id', builder: (_, s) => ReviewScreen(receiptId: s.pathParameters['id']!)),
      GoRoute(parentNavigatorKey: _rootKey, path: '/quick-add', builder: (_, s) => QuickAddScreen(initialText: s.uri.queryParameters['text'])),
      GoRoute(parentNavigatorKey: _rootKey, path: '/insights', builder: (_, _) => const InsightsScreen()),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/insights/ask',
        builder: (_, s) => AskScreen(chatId: s.uri.queryParameters['chat'], initialQuestion: s.uri.queryParameters['q']),
      ),
      GoRoute(parentNavigatorKey: _rootKey, path: '/budgets', redirect: (_, _) => '/plan'),
      GoRoute(parentNavigatorKey: _rootKey, path: '/more/accounts', builder: (_, _) => const AccountsScreen()),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/more/accounts/:id',
        builder: (_, s) => AccountDetailScreen(accountId: s.pathParameters['id']!),
      ),
      GoRoute(parentNavigatorKey: _rootKey, path: '/more/debts', builder: (_, _) => const DebtsScreen()),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/more/debts/:id',
        builder: (_, s) => DebtDetailScreen(personId: s.pathParameters['id']!),
      ),
      GoRoute(parentNavigatorKey: _rootKey, path: '/more/categories', builder: (_, _) => const CategoriesScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/more/recurring', builder: (_, _) => const RecurringScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/more/rules', builder: (_, _) => const MerchantRulesScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/more/reports', builder: (_, _) => const ReportsScreen()),
      GoRoute(parentNavigatorKey: _rootKey, path: '/more/import', builder: (_, _) => const ImportScreen()),
    ],
  );
});
