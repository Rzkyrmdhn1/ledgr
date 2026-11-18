import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/app/router.dart';
import 'package:ledgr/data/finance_calc.dart';
import 'package:ledgr/data/models.dart';
import 'package:ledgr/state/providers.dart';

import '../helpers.dart';

/// Form tambah/ubah/hapus di halaman kelola (minggu 2).
void main() {
  Future<ProviderContainer> open(WidgetTester tester, String route) async {
    final c = await pumpLedgr(tester);
    c.read(routerProvider).push(route);
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('form_save')));
    await tester.tap(find.byKey(const Key('form_save')));
    await tester.pumpAndSettle();
  }

  group('Kantong', () {
    testWidgets('tambah kantong baru dengan saldo awal -> total kekayaan naik', (tester) async {
      final c = await open(tester, Routes.wallets);
      final before = FinanceCalc.totalBalance(c.read(ledgerProvider));

      await tester.tap(find.byKey(const Key('fab_wallet')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('wallet_name')), 'Dana');
      await tester.enterText(
        find.descendant(of: find.byKey(const Key('wallet_initial')), matching: find.byType(EditableText)),
        '50000',
      );
      await tester.pump();
      expect(find.text('50.000'), findsOneWidget, reason: 'nominal diformat saat diketik');
      await save(tester);

      final l = c.read(ledgerProvider);
      expect(l.wallets.last.name, 'Dana');
      expect(FinanceCalc.totalBalance(l), before + 50000);
      expect(find.text('Kantong ditambahkan'), findsOneWidget);
    });

    testWidgets('nama kosong dan nama 31 karakter ditolak', (tester) async {
      await open(tester, Routes.wallets);
      await tester.tap(find.byKey(const Key('fab_wallet')));
      await tester.pumpAndSettle();
      await save(tester);
      expect(find.text('Nama kantong wajib diisi'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('wallet_name')), 'a' * 31);
      await save(tester);
      expect(find.text('Nama kantong maksimal 30 karakter'), findsOneWidget);
    });

    testWidgets('kantong yang masih dipakai transaksi tidak bisa dihapus', (tester) async {
      final c = await open(tester, Routes.wallets);
      final n = c.read(ledgerProvider).wallets.length;
      await tester.tap(find.byKey(const Key('wallet_card_w_cash')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('form_delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_item')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Kantong masih dipakai'), findsOneWidget);
      expect(c.read(ledgerProvider).wallets.length, n);
    });

    testWidgets('menurunkan saldo awal sampai saldo minus ditolak (#6)', (tester) async {
      final c = await open(tester, Routes.wallets);
      // Habiskan saldo Tunai sampai tepat 0, lalu coba turunkan saldo awalnya Rp1.000.
      final n = c.read(ledgerProvider.notifier);
      final balance = FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash');
      n.addTxn(type: TxnType.expense, amount: balance, walletId: 'w_cash', categoryId: 'c_makan', date: kToday);
      final initial = c.read(ledgerProvider).walletById('w_cash')!.initialBalance;
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('wallet_card_w_cash')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(of: find.byKey(const Key('wallet_initial')), matching: find.byType(EditableText)),
        '${initial - 1000}',
      );
      await save(tester);
      expect(find.byKey(const Key('form_message')), findsOneWidget);
      expect(find.textContaining('Saldo awal terlalu kecil'), findsOneWidget);
      expect(c.read(ledgerProvider).walletById('w_cash')!.initialBalance, initial);
      expect(FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash'), 0);
    });
  });

  group('Kategori', () {
    testWidgets('tambah kategori pengeluaran; nama kembar ditolak', (tester) async {
      final c = await open(tester, Routes.categories);
      await tester.tap(find.byKey(const Key('fab_category')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('category_name')), 'makan');
      await save(tester);
      expect(find.text('Kategori "makan" sudah ada'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('category_name')), 'Kopi');
      await tester.tap(find.byKey(const Key('icon_jajan')));
      await save(tester);
      final cat = c.read(ledgerProvider).categories.last;
      expect((cat.name, cat.type, cat.iconKey), ('Kopi', TxnType.expense, 'jajan'));
    });

    testWidgets('kategori yang dipakai transaksi tidak bisa dihapus', (tester) async {
      final c = await open(tester, Routes.categories);
      await tester.tap(find.byKey(const Key('category_card_c_makan')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('form_delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_item')));
      await tester.pumpAndSettle();
      expect(find.textContaining('masih dipakai'), findsOneWidget);
      expect(c.read(ledgerProvider).categoryById('c_makan'), isNotNull);
    });
  });

  group('Anggaran', () {
    testWidgets('ubah batas anggaran Jajan lalu hapus', (tester) async {
      final c = await open(tester, Routes.budget);
      await tester.tap(find.byKey(const Key('budget_c_jajan')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(of: find.byKey(const Key('budget_limit')), matching: find.byType(EditableText)),
        '300000',
      );
      await save(tester);
      expect(c.read(ledgerProvider).budgets.firstWhere((b) => b.categoryId == 'c_jajan').limit, 300000);

      await tester.tap(find.byKey(const Key('budget_c_jajan')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('form_delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_item')));
      await tester.pumpAndSettle();
      expect(c.read(ledgerProvider).budgets.where((b) => b.categoryId == 'c_jajan'), isEmpty);
    });

    testWidgets('batas 0 ditolak', (tester) async {
      await open(tester, Routes.budget);
      await tester.tap(find.byKey(const Key('fab_budget')));
      await tester.pumpAndSettle();
      await save(tester);
      expect(find.text('Batas per bulan harus lebih dari 0'), findsOneWidget);
    });
  });

  group('Target tabungan', () {
    testWidgets('tambah target, menabung, lalu ambil melebihi saldo ditolak', (tester) async {
      final c = await open(tester, Routes.goals);
      await tester.tap(find.byKey(const Key('fab_goal')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('goal_name')), 'Motor');
      await tester.enterText(
        find.descendant(of: find.byKey(const Key('goal_target')), matching: find.byType(EditableText)),
        '15000000',
      );
      await save(tester);
      final g = c.read(ledgerProvider).goals.last;
      expect((g.name, g.target, g.saved), ('Motor', 15000000, 0));

      await tester.ensureVisible(find.byKey(Key('goal_deposit_${g.id}')));
      await tester.tap(find.byKey(Key('goal_deposit_${g.id}')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(of: find.byKey(const Key('goal_amount')), matching: find.byType(EditableText)),
        '200000',
      );
      await save(tester);
      expect(c.read(ledgerProvider).goals.last.saved, 200000);

      await tester.tap(find.byKey(Key('goal_deposit_${g.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ambil'));
      await tester.enterText(
        find.descendant(of: find.byKey(const Key('goal_amount')), matching: find.byType(EditableText)),
        '300000',
      );
      await save(tester);
      expect(find.text('Jumlah tabungan tidak boleh kurang dari 0.'), findsOneWidget);
      expect(c.read(ledgerProvider).goals.last.saved, 200000);
    });
  });

  group('Utang-piutang', () {
    testWidgets('tambah piutang -> muncul di tab Piutang', (tester) async {
      final c = await open(tester, Routes.debts);
      await tester.tap(find.byKey(const Key('fab_debt')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dia berutang'));
      await tester.enterText(find.byKey(const Key('debt_person')), 'Sari');
      await tester.enterText(
        find.descendant(of: find.byKey(const Key('debt_amount')), matching: find.byType(EditableText)),
        '75000',
      );
      await save(tester);
      final d = c.read(ledgerProvider).debts.last;
      expect((d.person, d.amount, d.owedToMe), ('Sari', 75000, true));
      await tester.tap(find.text('Piutang'));
      await tester.pumpAndSettle();
      expect(find.text('Sari'), findsWidgets);
    });
  });
}
