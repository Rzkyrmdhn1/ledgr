import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/core/utils/currency.dart';
import 'package:ledgr/data/finance_calc.dart';
import 'package:ledgr/data/models.dart';
import 'package:ledgr/state/providers.dart';

import '../helpers.dart';

/// Test regresi untuk masukan uji coba teman (BUG_DAN_MASUKAN.md no. 4-7).
void main() {
  Future<void> openHistory(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('nav_1')));
    await tester.pumpAndSettle();
  }

  group('#6 saldo tidak boleh minus', () {
    testWidgets('transfer melebihi saldo: peringatan langsung, Simpan ditolak, saldo tetap', (tester) async {
      final c = await pumpLedgr(tester);
      final cash = FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash');
      final count = c.read(ledgerProvider).txns.length;

      await tester.tap(find.byKey(const Key('qa_transfer')));
      await tester.pumpAndSettle();
      // Ketik nominal = saldo Tunai + 1.000 (keypad: digit demi digit).
      await typeAmount(tester, '${cash + 1000}');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('balance_warning')), findsOneWidget, reason: 'peringatan kuning sebelum Simpan');
      expect(find.textContaining('Saldo Tunai tidak cukup'), findsOneWidget);

      await tester.tap(find.byKey(const Key('save_txn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('form_error')), findsOneWidget, reason: 'berubah jadi merah setelah Simpan');
      expect(find.text('Catat transaksi'), findsOneWidget, reason: 'tetap di halaman, tidak tersimpan');
      expect(c.read(ledgerProvider).txns.length, count);
      expect(FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash'), cash);
    });

    testWidgets('transfer tepat sebesar saldo diterima (batas), saldo jadi 0', (tester) async {
      final c = await pumpLedgr(tester);
      final cash = FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash');

      await tester.tap(find.byKey(const Key('qa_transfer')));
      await tester.pumpAndSettle();
      await typeAmount(tester, '$cash');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('balance_warning')), findsNothing);
      await tester.tap(find.byKey(const Key('save_txn')));
      await tester.pumpAndSettle();
      expect(FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash'), 0);
    });

    testWidgets('pengeluaran melebihi saldo juga diblokir; peringatan hilang saat nominal dikurangi', (tester) async {
      final c = await pumpLedgr(tester);
      final cash = FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash');

      await tester.tap(find.byKey(const Key('fab_add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pick_category')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cat_c_makan')));
      await tester.pumpAndSettle();
      // Kantong default = kantong pertama (Tunai).
      await typeAmount(tester, '${cash}0'); // 10x saldo
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_txn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('form_error')), findsOneWidget);
      expect(FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash'), cash);

      // Hapus satu digit terakhir -> kembali sama dengan saldo -> boleh.
      await tester.tap(find.byKey(const Key('key_⌫')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('form_error')), findsNothing);
      expect(find.byKey(const Key('balance_warning')), findsNothing);
    });

    test('notifier juga menolak (pengaman kedua) dan pemasukan tidak pernah diblokir', () {
      final c = ProviderContainerForTest.create();
      final n = c.read(ledgerProvider.notifier);
      final cash = FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash');
      expect(
        () =>
            n.addTxn(type: TxnType.expense, amount: cash + 1, walletId: 'w_cash', categoryId: 'c_makan', date: kToday),
        throwsA(isA<InsufficientBalanceException>()),
      );
      n.addTxn(type: TxnType.income, amount: 5000000, walletId: 'w_cash', categoryId: 'c_gaji', date: kToday);
      expect(FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash'), cash + 5000000);
    });
  });

  group('#4 konfirmasi sebelum hapus', () {
    testWidgets('geser lalu Batal: transaksi tetap ada', (tester) async {
      final c = await pumpLedgr(tester);
      final n = c.read(ledgerProvider).txns.length;
      final first = c.read(ledgerProvider).txns.first;
      await openHistory(tester);

      await tester.drag(find.byKey(Key('txn_${first.id}')), const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Hapus transaksi?'), findsOneWidget, reason: 'tidak langsung terhapus');
      await tester.tap(find.byKey(const Key('cancel_delete')));
      await tester.pumpAndSettle();
      expect(c.read(ledgerProvider).txns.length, n);
      expect(find.byKey(Key('txn_${first.id}')), findsOneWidget, reason: 'baris kembali ke tempatnya');
    });

    testWidgets('geser lalu Hapus: terhapus dan bisa diurungkan', (tester) async {
      final c = await pumpLedgr(tester);
      final n = c.read(ledgerProvider).txns.length;
      final first = c.read(ledgerProvider).txns.first;
      await openHistory(tester);

      await tester.drag(find.byKey(Key('txn_${first.id}')), const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete')));
      await tester.pumpAndSettle();
      expect(c.read(ledgerProvider).txns.length, n - 1);
      await tester.tap(find.text('Urungkan'));
      await tester.pumpAndSettle();
      expect(c.read(ledgerProvider).txns.length, n);
    });

    test('menghapus pemasukan yang uangnya sudah terpakai ditolak', () {
      final c = ProviderContainerForTest.create();
      final n = c.read(ledgerProvider.notifier);
      final cash = FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash');
      final incomeId = n.addTxn(
        type: TxnType.income,
        amount: 1000000,
        walletId: 'w_cash',
        categoryId: 'c_gaji',
        date: kToday,
      );
      n.addTxn(type: TxnType.expense, amount: cash + 1000000, walletId: 'w_cash', categoryId: 'c_makan', date: kToday);
      expect(() => n.deleteTxn(incomeId), throwsA(isA<InsufficientBalanceException>()));
      expect(c.read(ledgerProvider).txnById(incomeId), isNotNull);
    });
  });

  group('#5 menu aksi cepat (tahan transaksi)', () {
    testWidgets('tahan -> menu muncul dengan pilihan; ketuk luar menutup', (tester) async {
      final c = await pumpLedgr(tester);
      final first = c.read(ledgerProvider).txns.first;
      await openHistory(tester);

      await tester.longPress(find.byKey(Key('txn_${first.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quick_menu')), findsOneWidget);
      for (final label in ['Lihat detail', 'Edit', 'Ubah catatan', 'Duplikat ke hari ini', 'Salin nominal', 'Hapus']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // Melepas jari tanpa menggeser tidak memilih apa pun.
      expect(c.read(ledgerProvider).txns.length, greaterThan(0));
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quick_menu')), findsNothing);
    });

    testWidgets('tahan, geser jari ke "Duplikat", lepas -> transaksi baru hari ini', (tester) async {
      final c = await pumpLedgr(tester);
      final n = c.read(ledgerProvider).txns.length;
      final first = c.read(ledgerProvider).txns.first;
      await openHistory(tester);

      final start = tester.getCenter(find.byKey(Key('txn_${first.id}')));
      final gesture = await tester.startGesture(start);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quick_menu')), findsOneWidget);
      // Geser bertahap ke pilihan Duplikat lalu lepas.
      final target = tester.getCenter(find.byKey(const Key('menu_duplicate')));
      await gesture.moveTo(Offset.lerp(start, target, 0.5)!);
      await tester.pump();
      await gesture.moveTo(target);
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      final l = c.read(ledgerProvider);
      expect(l.txns.length, n + 1);
      expect(l.txns.where((t) => t.amount == first.amount && t.date == kToday), isNotEmpty);
      expect(find.textContaining('Diduplikat'), findsOneWidget);
    });

    testWidgets('ubah catatan lewat menu', (tester) async {
      final c = await pumpLedgr(tester);
      final first = c.read(ledgerProvider).txns.first;
      await openHistory(tester);

      await tester.longPress(find.byKey(Key('txn_${first.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu_note')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('menu_note_field')), 'Nasi padang');
      await tester.tap(find.byKey(const Key('menu_note_save')));
      await tester.pumpAndSettle();
      expect(c.read(ledgerProvider).txnById(first.id)!.note, 'Nasi padang');
    });

    testWidgets('salin nominal ke clipboard', (tester) async {
      final c = await pumpLedgr(tester);
      final first = c.read(ledgerProvider).txns.first;
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await openHistory(tester);

      await tester.longPress(find.byKey(Key('txn_${first.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu_copyAmount')));
      await tester.pumpAndSettle();
      expect(copied, '${first.amount}');
      expect(find.text('Nominal ${formatRupiah(first.amount)} disalin'), findsOneWidget);
    });

    testWidgets('hapus lewat menu tetap minta konfirmasi', (tester) async {
      final c = await pumpLedgr(tester);
      final n = c.read(ledgerProvider).txns.length;
      final first = c.read(ledgerProvider).txns.first;
      await openHistory(tester);

      await tester.longPress(find.byKey(Key('txn_${first.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu_delete')));
      await tester.pumpAndSettle();
      expect(find.text('Hapus transaksi?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_delete')));
      await tester.pumpAndSettle();
      expect(c.read(ledgerProvider).txns.length, n - 1);
    });
  });

  group('#7 grafik arus kas', () {
    testWidgets('label sumbu bulat tanpa koma dan label tanggal M1 / 1-7 Nov', (tester) async {
      await pumpLedgr(tester);
      await tester.tap(find.byKey(const Key('nav_2')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('flow_chart')), 300);
      await tester.pumpAndSettle();

      expect(find.text('M1'), findsOneWidget);
      expect(find.text('1-7 Nov'), findsOneWidget);
      expect(find.text('29-30 Nov'), findsOneWidget);
      // Semua label sumbu kiri tanpa koma.
      final axisTexts = tester
          .widgetList<Text>(find.descendant(of: find.byKey(const Key('flow_chart')), matching: find.byType(Text)))
          .map((t) => t.data ?? '')
          .where((s) => s.endsWith(' rb') || s.endsWith(' jt'));
      expect(axisTexts, isNotEmpty);
      for (final s in axisTexts) {
        expect(s.contains(','), isFalse, reason: 'label "$s" tidak boleh berkoma');
      }
    });
  });
}
