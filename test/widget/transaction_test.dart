import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/core/utils/currency.dart';
import 'package:ledgr/data/finance_calc.dart';
import 'package:ledgr/data/models.dart';
import 'package:ledgr/state/providers.dart';

import '../helpers.dart';

void main() {
  testWidgets('catat pengeluaran lewat keypad -> saldo berkurang', (tester) async {
    final c = await pumpLedgr(tester);
    final before = FinanceCalc.totalBalance(c.read(ledgerProvider));
    final count = c.read(ledgerProvider).txns.length;

    await tester.tap(find.byKey(const Key('fab_add')));
    await tester.pumpAndSettle();
    expect(find.text('Catat transaksi'), findsOneWidget);

    // Nominal 0: tombol simpan nonaktif.
    final save = find.byKey(const Key('save_txn'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await typeAmount(tester, '25k');
    await tester.pumpAndSettle();
    expect(find.text('Rp25.000'), findsOneWidget);

    // Tanpa kategori: ditolak dengan pesan.
    await tester.tap(save);
    await tester.pump();
    expect(find.text('Pilih kategori dulu'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pick_category')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cat_c_makan')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('note_field')), 'Bakso');
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('Tersimpan! Rp25.000'), findsOneWidget);
    final l = c.read(ledgerProvider);
    expect(l.txns.length, count + 1);
    expect(FinanceCalc.totalBalance(l), before - 25000);
    expect(find.text(formatRupiah(before - 25000)), findsOneWidget, reason: 'kartu saldo beranda ikut berubah');
  });

  testWidgets('hapus digit dan batas maksimal keypad', (tester) async {
    await pumpLedgr(tester);
    await tester.tap(find.byKey(const Key('fab_add')));
    await tester.pumpAndSettle();
    await typeAmount(tester, '123');
    await tester.tap(find.byKey(const Key('key_⌫')));
    await tester.pumpAndSettle();
    expect(find.text('Rp12'), findsOneWidget);

    await typeAmount(tester, '99999999'); // total jadi 10 digit = 1.299.999.999? -> 12 lalu 8 digit
    await tester.pumpAndSettle();
    expect(find.text('Rp1.299.999.999'), findsOneWidget);
    await typeAmount(tester, '9'); // 11 digit: diabaikan
    await tester.pump();
    expect(find.text('Rp1.299.999.999'), findsOneWidget);
    expect(find.text('Nominal maksimal Rp9.999.999.999'), findsOneWidget);
  });

  testWidgets('transfer ke kantong yang sama ditolak, ke kantong lain berhasil', (tester) async {
    final c = await pumpLedgr(tester);
    final total = FinanceCalc.totalBalance(c.read(ledgerProvider));
    final monthExpense = FinanceCalc.sumOf(FinanceCalc.inMonth(c.read(ledgerProvider).txns, kToday), TxnType.expense);

    await tester.tap(find.byKey(const Key('qa_transfer')));
    await tester.pumpAndSettle();
    await typeAmount(tester, '50k');

    // Ubah tujuan jadi sama dengan asal (Tunai).
    await tester.tap(find.byKey(const Key('pick_to')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wallet_to_w_cash')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save_txn')));
    await tester.pump();
    expect(find.text('Kantong asal dan tujuan harus berbeda'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pick_to')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wallet_to_w_ewallet')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save_txn')));
    await tester.pumpAndSettle();

    final l = c.read(ledgerProvider);
    expect(l.txns.first.type, TxnType.transfer);
    expect(FinanceCalc.totalBalance(l), total, reason: 'transfer tidak mengubah total');
    expect(
      FinanceCalc.sumOf(FinanceCalc.inMonth(l.txns, kToday), TxnType.expense),
      monthExpense,
      reason: 'transfer tidak dihitung sebagai pengeluaran',
    );
  });

  testWidgets('riwayat: cari tanpa hasil, filter jenis transfer', (tester) async {
    await pumpLedgr(tester);
    await tester.tap(find.byKey(const Key('nav_1')));
    await tester.pumpAndSettle();
    expect(find.text('Hari ini'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('search_field')), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada yang cocok'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('search_field')), 'kopi');
    await tester.pumpAndSettle();
    expect(find.textContaining('Kopi susu'), findsWidgets);

    await tester.enterText(find.byKey(const Key('search_field')), '');
    await tester.pumpAndSettle();
    // Deretan chip bisa lebih lebar dari layar, jadi geser dulu sampai chip Transfer terlihat.
    await tester.dragUntilVisible(
      find.byKey(const Key('chip_transfer')),
      find.byKey(const Key('type_chips')),
      const Offset(-150, 0),
    );
    await tester.ensureVisible(find.byKey(const Key('chip_transfer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chip_transfer')));
    await tester.pumpAndSettle();
    expect(find.text('Transfer'), findsWidgets);
    expect(find.text('Makan'), findsNothing, reason: 'hanya transfer yang tampil');
  });

  testWidgets('detail -> hapus -> urungkan', (tester) async {
    final c = await pumpLedgr(tester);
    final n = c.read(ledgerProvider).txns.length;
    final first = c.read(ledgerProvider).txns.first;

    await tester.tap(find.byKey(const Key('nav_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('txn_${first.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Detail transaksi'), findsOneWidget);

    await tester.tap(find.byKey(const Key('delete_txn')));
    await tester.pumpAndSettle();
    expect(find.text('Hapus transaksi?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm_delete')));
    await tester.pumpAndSettle();
    expect(c.read(ledgerProvider).txns.length, n - 1);
    expect(find.text('Transaksi dihapus'), findsOneWidget);

    await tester.tap(find.text('Urungkan'));
    await tester.pumpAndSettle();
    expect(c.read(ledgerProvider).txns.length, n);
  });

  testWidgets('edit transaksi dari detail', (tester) async {
    final c = await pumpLedgr(tester);
    final t = c.read(ledgerProvider).txns.firstWhere((t) => t.type == TxnType.expense);
    await tester.tap(find.byKey(const Key('nav_1')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(Key('txn_${t.id}')), 200, scrollable: scrollableOf('history_list'));
    await tester.tap(find.byKey(Key('txn_${t.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit_txn')));
    await tester.pumpAndSettle();
    expect(find.text('Edit transaksi'), findsOneWidget);
    expect(find.text(formatRupiah(t.amount)), findsOneWidget, reason: 'nominal lama terisi');

    await tester.tap(find.byKey(const Key('key_⌫')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('save_txn')));
    await tester.pumpAndSettle();
    expect(c.read(ledgerProvider).txnById(t.id)!.amount, t.amount ~/ 10);
    expect(find.text('Perubahan disimpan'), findsOneWidget);
  });

  testWidgets('nominal tidak tampil dobel saat mengetik cepat (bug #2)', (tester) async {
    await pumpLedgr(tester);
    await tester.tap(find.byKey(const Key('fab_add')));
    await tester.pumpAndSettle();
    // Ketik cepat tanpa menunggu animasi selesai.
    for (final k in ['2', '1', '1', '1', '1', '1']) {
      await tester.tap(find.byKey(Key('key_$k')));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byKey(const Key('amount_display')), findsOneWidget, reason: 'hanya satu teks nominal di layar');
    }
    expect(find.text('Rp211.111'), findsOneWidget);
  });
}
