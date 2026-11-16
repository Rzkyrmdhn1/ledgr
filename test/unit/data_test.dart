import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/core/theme/palettes.dart';
import 'package:ledgr/data/dummy_data.dart';
import 'package:ledgr/data/finance_calc.dart';
import 'package:ledgr/data/models.dart';
import 'package:ledgr/state/providers.dart';

void main() {
  final today = DateTime(2026, 11, 16, 20);

  group('data contoh', () {
    for (final entry in {
      'pribadi': DummyData.personal(today: today),
      'usaha': DummyData.business(today: today),
    }.entries) {
      final l = entry.value;
      test('${entry.key}: referensi kategori & kantong valid', () {
        final ids = l.txns.map((t) => t.id).toSet();
        expect(ids.length, l.txns.length, reason: 'id transaksi harus unik');
        for (final t in l.txns) {
          expect(t.amount, greaterThan(0));
          expect(l.walletById(t.walletId), isNotNull);
          expect(t.date.isAfter(today), isFalse, reason: 'tidak boleh ada transaksi di masa depan');
          if (t.type == TxnType.transfer) {
            expect(l.walletById(t.toWalletId), isNotNull);
            expect(t.toWalletId, isNot(t.walletId));
            expect(t.categoryId, isNull);
          } else {
            final c = l.categoryById(t.categoryId);
            expect(c, isNotNull);
            expect(c!.type, t.type, reason: 'jenis kategori cocok dengan jenis transaksi');
          }
        }
        for (final b in l.budgets) {
          expect(l.categoryById(b.categoryId)?.type, TxnType.expense);
        }
      });
      test('${entry.key}: semua saldo kantong tidak negatif', () {
        for (final w in l.wallets) {
          expect(FinanceCalc.walletBalance(l, w.id), greaterThanOrEqualTo(0), reason: w.name);
        }
      });
      test('${entry.key}: deterministik', () {
        final again = entry.key == 'pribadi' ? DummyData.personal(today: today) : DummyData.business(today: today);
        expect(again.txns.length, l.txns.length);
        expect(FinanceCalc.totalBalance(again), FinanceCalc.totalBalance(l));
      });
    }
    test('buku kosong hanya punya 1 kantong dan kategori bawaan', () {
      final e = DummyData.empty(
        mode: BookMode.business,
        ownerName: 'A',
        bookName: 'B',
        walletName: 'Kas',
        initialBalance: 50000,
      );
      expect(e.txns, isEmpty);
      expect(e.wallets.single.initialBalance, 50000);
      expect(e.categories, DummyData.businessCategories);
      expect(FinanceCalc.totalBalance(e), 50000);
    });
  });

  group('palet Color Hunt', () {
    test('8 palet, masing-masing 4 warna, id unik', () {
      expect(kPalettes.length, 8);
      expect(kPalettes.map((p) => p.id).toSet().length, 8);
      for (final p in kPalettes) {
        expect(p.swatches.length, 4);
        expect(p.sourceUrl, startsWith('https://colorhunt.co/palette/'));
      }
    });
    test('id tidak dikenal kembali ke palet bawaan', () {
      expect(paletteById('tidak_ada').id, kTealNight.id);
    });
  });

  group('LedgerNotifier (state)', () {
    ProviderContainer make() {
      final c = ProviderContainer(overrides: [clockProvider.overrideWithValue(() => today)]);
      addTearDown(c.dispose);
      return c;
    }

    test('tambah pengeluaran mengurangi saldo kantong', () {
      final c = make();
      final before = FinanceCalc.walletBalance(c.read(ledgerProvider), 'w_cash');
      c
          .read(ledgerProvider.notifier)
          .addTxn(
            type: TxnType.expense,
            amount: 25000,
            walletId: 'w_cash',
            categoryId: 'c_makan',
            date: today,
            note: '  Bakso  ',
          );
      final l = c.read(ledgerProvider);
      expect(FinanceCalc.walletBalance(l, 'w_cash'), before - 25000);
      expect(l.txns.first.note, 'Bakso', reason: 'catatan di-trim dan transaksi terbaru di atas');
    });

    test('transfer: kategori dibuang, total tetap', () {
      final c = make();
      final total = FinanceCalc.totalBalance(c.read(ledgerProvider));
      final id = c
          .read(ledgerProvider.notifier)
          .addTxn(
            type: TxnType.transfer,
            amount: 50000,
            walletId: 'w_bank',
            toWalletId: 'w_cash',
            categoryId: 'c_makan',
            date: today,
          );
      final l = c.read(ledgerProvider);
      expect(l.txnById(id)!.categoryId, isNull);
      expect(FinanceCalc.totalBalance(l), total);
    });

    test('hapus lalu urungkan mengembalikan transaksi', () {
      final c = make();
      final n = c.read(ledgerProvider).txns.length;
      final firstId = c.read(ledgerProvider).txns.first.id;
      final removed = c.read(ledgerProvider.notifier).deleteTxn(firstId);
      expect(c.read(ledgerProvider).txns.length, n - 1);
      c.read(ledgerProvider.notifier).restoreTxn(removed!);
      expect(c.read(ledgerProvider).txns.length, n);
      expect(c.read(ledgerProvider.notifier).deleteTxn('tidak_ada'), isNull);
    });

    test('edit transaksi', () {
      final c = make();
      final t = c.read(ledgerProvider).txns.firstWhere((t) => t.type == TxnType.expense);
      c.read(ledgerProvider.notifier).updateTxn(t.copyWith(amount: 1234, note: 'diubah'));
      final u = c.read(ledgerProvider).txnById(t.id)!;
      expect(u.amount, 1234);
      expect(u.note, 'diubah');
    });

    test('setup buku usaha kosong dan pindah mode', () {
      final c = make();
      c
          .read(ledgerProvider.notifier)
          .setupBook(
            mode: BookMode.business,
            ownerName: 'Rina',
            bookName: 'Warung',
            withSampleData: false,
            walletName: 'Kas',
            initialBalance: 100000,
          );
      var l = c.read(ledgerProvider);
      expect(l.book.isBusiness, isTrue);
      expect(l.book.ownerName, 'Rina');
      expect(l.txns, isEmpty);
      c.read(ledgerProvider.notifier).switchMode(BookMode.personal);
      l = c.read(ledgerProvider);
      expect(l.book.mode, BookMode.personal);
      expect(l.book.ownerName, 'Rina', reason: 'nama pemilik ikut saat pindah buku');
    });

    test('tandai utang lunas', () {
      final c = make();
      c.read(ledgerProvider.notifier).toggleDebtPaid('d_1');
      expect(c.read(ledgerProvider).debts.firstWhere((d) => d.id == 'd_1').paid, isTrue);
    });
  });
}
