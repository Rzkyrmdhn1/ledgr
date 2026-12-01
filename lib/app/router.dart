import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/models.dart';
import '../features/account/account_page.dart';
import '../features/budget/budget_page.dart';
import '../features/categories/categories_page.dart';
import '../features/debts/debts_page.dart';
import '../features/goals/goals_page.dart';
import '../features/home/home_page.dart';
import '../features/lock/security_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/onboarding/setup_page.dart';
import '../features/onboarding/splash_page.dart';
import '../features/profile/profile_page.dart';
import '../features/reminders/reminders_page.dart';
import '../features/stats/stats_page.dart';
import '../features/transactions/add_transaction_page.dart';
import '../features/transactions/history_page.dart';
import '../features/transactions/transaction_detail_page.dart';
import '../features/wallets/wallets_page.dart';
import 'shell_scaffold.dart';

/// Nama rute di satu tempat supaya tidak salah ketik.
class Routes {
  const Routes._();
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const setup = '/setup';
  static const home = '/home';
  static const history = '/history';
  static const stats = '/stats';
  static const profile = '/profile';
  static const add = '/add';
  static const budget = '/budget';
  static const wallets = '/wallets';
  static const categories = '/categories';
  static const goals = '/goals';
  static const debts = '/debts';
  static const account = '/account';
  static const security = '/security';
  static const reminders = '/reminders';
  static String txn(String id) => '/txn/$id';

  /// Rute tambah transaksi dengan jenis awal, atau mode edit.
  static String addWith({TxnType? type, String? editId}) {
    final q = <String, String>{'type': ?type?.name, 'edit': ?editId};
    return Uri(path: add, queryParameters: q.isEmpty ? null : q).toString();
  }
}

/// Transisi halaman: geser sedikit ke atas + memudar (lebih halus dari default).
CustomTransitionPage<void> _fadeSlide(GoRouterState state, Widget child) => CustomTransitionPage<void>(
  key: state.pageKey,
  child: child,
  transitionDuration: const Duration(milliseconds: 280),
  reverseTransitionDuration: const Duration(milliseconds: 220),
  transitionsBuilder: (context, animation, secondary, child) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  },
);

/// Router dibuat per [ProviderScope], jadi setiap test mendapat router baru.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: Routes.splash,
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashPage()),
      GoRoute(path: Routes.onboarding, pageBuilder: (_, s) => _fadeSlide(s, const OnboardingPage())),
      GoRoute(path: Routes.setup, pageBuilder: (_, s) => _fadeSlide(s, const SetupPage())),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => ShellScaffold(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.home, builder: (_, _) => const HomePage())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.history, builder: (_, _) => const HistoryPage())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.stats, builder: (_, _) => const StatsPage())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.profile, builder: (_, _) => const ProfilePage())],
          ),
        ],
      ),
      GoRoute(
        path: Routes.add,
        pageBuilder: (_, s) {
          final typeName = s.uri.queryParameters['type'];
          final type = TxnType.values.where((t) => t.name == typeName).firstOrNull;
          return _fadeSlide(
            s,
            AddTransactionPage(initialType: type ?? TxnType.expense, editId: s.uri.queryParameters['edit']),
          );
        },
      ),
      GoRoute(
        path: '/txn/:id',
        pageBuilder: (_, s) => _fadeSlide(s, TransactionDetailPage(txnId: s.pathParameters['id']!)),
      ),
      GoRoute(path: Routes.budget, pageBuilder: (_, s) => _fadeSlide(s, const BudgetPage())),
      GoRoute(path: Routes.wallets, pageBuilder: (_, s) => _fadeSlide(s, const WalletsPage())),
      GoRoute(path: Routes.categories, pageBuilder: (_, s) => _fadeSlide(s, const CategoriesPage())),
      GoRoute(path: Routes.goals, pageBuilder: (_, s) => _fadeSlide(s, const GoalsPage())),
      GoRoute(path: Routes.debts, pageBuilder: (_, s) => _fadeSlide(s, const DebtsPage())),
      GoRoute(path: Routes.account, pageBuilder: (_, s) => _fadeSlide(s, const AccountPage())),
      GoRoute(path: Routes.security, pageBuilder: (_, s) => _fadeSlide(s, const SecurityPage())),
      GoRoute(path: Routes.reminders, pageBuilder: (_, s) => _fadeSlide(s, const RemindersPage())),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
