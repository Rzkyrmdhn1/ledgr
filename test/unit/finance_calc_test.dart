import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/data/dummy_data.dart';
import 'package:ledgr/data/finance_calc.dart';
import 'package:ledgr/data/models.dart';

/// Buku kecil yang angkanya bisa dihitung manual.
Ledger smallLedger() {
  const cats = [
    Category(id: 'makan', name: 'Makan', type: TxnType.expense, iconKey: 'makan', color: 0),
    Category(id: 'jajan', name: 'Jajan', type: TxnType.expense, iconKey: 'jajan', color: 0),
    Category(id: 'gaji', name: 'Gaji', type: TxnType.income, iconKey: 'gaji', color: 0),
  ];
  return Ledger(
    book: const Book(id: 'b', name: 'Tes', mode: BookMode.personal, ownerName: 'Tes'),
    wallets: const [
      Wallet(id: 'cash', name: 'Tunai', type: WalletType.cash, iconKey: 'cash', color: 0, initialBalance: 100000),
      Wallet(id: 'bank', name: 'Bank', type: WalletType.bank, iconKey: 'bank', color: 0, initialBalance: 1000000),
    ],
    categories: cats,
    txns: [
      Txn(
        id: '1',
        type: TxnType.income,
        amount: 500000,
        walletId: 'bank',
        categoryId: 'gaji',
        date: DateTime(2026, 11, 1, 8),
      ),
      Txn(
        id: '2',
        type: TxnType.expense,
        amount: 30000,
        walletId: 'cash',
        categoryId: 'makan',
        date: DateTime(2026, 11, 2, 12),
        note: 'Nasi padang',
      ),
      Txn(
        id: '3',
        type: TxnType.expense,
        amount: 20000,
        walletId: 'cash',
        categoryId: 'jajan',
        date: DateTime(2026, 11, 2, 15),
        note: 'Kopi',
      ),
      Txn(
        id: '4',
        type: TxnType.transfer,
        amount: 200000,
        walletId: 'bank',
        toWalletId: 'cash',
        date: DateTime(2026, 11, 3, 9),
      ),
      Txn(
        id: '5',
        type: TxnType.expense,
        amount: 50000,
        walletId: 'cash',
        categoryId: 'makan',
        date: DateTime(2026, 11, 3, 19),
      ),
      // Bulan lalu
      Txn(
        id: '6',
        type: TxnType.expense,
        amount: 40000,
        walletId: 'cash',
        categoryId: 'makan',
        date: DateTime(2026, 10, 2, 12),
      ),
    ],
    budgets: const [
      Budget(id: 'b1', categoryId: 'makan', limit: 100000),
      Budget(id: 'b2', categoryId: 'jajan', limit: 25000),
    ],
    goals: const [],
    debts: const [],
  );
}

void main() {
  final l = smallLedger();
  final today = DateTime(2026, 11, 3, 21);

  group('saldo (F11) dan transfer (F03)', () {
    test('saldo per kantong', () {
      // Tunai: 100.000 - 30.000 - 20.000 + 200.000 - 50.000 - 40.000 = 160.000
      expect(FinanceCalc.walletBalance(l, 'cash'), 160000);
      // Bank: 1.000.000 + 500.000 - 200.000 = 1.300.000
      expect(FinanceCalc.walletBalance(l, 'bank'), 1300000);
    });
    test('total kekayaan tidak berubah karena transfer', () {
      expect(FinanceCalc.totalBalance(l), 1460000);
      final tanpaTransfer = l.copyWith(txns: l.txns.where((t) => t.type != TxnType.transfer).toList());
      expect(FinanceCalc.totalBalance(tanpaTransfer), FinanceCalc.totalBalance(l));
    });
    test('transfer tidak dihitung sebagai pengeluaran', () {
      final nov = FinanceCalc.inMonth(l.txns, today);
      expect(FinanceCalc.sumOf(nov, TxnType.expense), 100000);
      expect(FinanceCalc.sumOf(nov, TxnType.income), 500000);
    });
    test('kantong tidak dikenal = 0', () {
      expect(FinanceCalc.walletBalance(l, 'tidak_ada'), 0);
    });
  });

  group('kategori dan grafik (F21, F22)', () {
    test('total per kategori urut terbesar, porsi benar', () {
      final totals = FinanceCalc.totalsByCategory(l, FinanceCalc.inMonth(l.txns, today), TxnType.expense);
      expect(totals.map((t) => t.category.id), ['makan', 'jajan']);
      expect(totals.first.amount, 80000);
      expect(totals.first.share, closeTo(0.8, 1e-9));
    });
    test('arus kas harian 7 hari', () {
      final flow = FinanceCalc.dailyFlow(l.txns, today, 7);
      expect(flow.length, 7);
      expect(flow.last.expense, 50000); // 3 Nov
      expect(flow[flow.length - 2].expense, 50000); // 2 Nov
      expect(flow[flow.length - 3].income, 500000); // 1 Nov
    });
    test('arus kas per minggu dan per bulan', () {
      final weeks = FinanceCalc.weeklyFlowInMonth(l.txns, today);
      expect(weeks.length, 5); // November 30 hari = 5 kelompok
      expect(weeks.first.expense, 100000);
      final months = FinanceCalc.monthlyFlowInYear(l.txns, 2026);
      expect(months.length, 12);
      expect(months[9].expense, 40000); // Oktober
      expect(months[10].income, 500000); // November
    });
  });

  group('riwayat (F05, F06)', () {
    test('kelompok per hari terbaru dulu dengan total bersih', () {
      final groups = FinanceCalc.groupByDay(FinanceCalc.inMonth(l.txns, today));
      expect(groups.length, 3);
      expect(groups.first.day, DateTime(2026, 11, 3));
      expect(groups.first.net, -50000); // transfer diabaikan
      expect(groups.last.net, 500000);
    });
    test('cari berdasarkan catatan, kategori, nominal', () {
      expect(FinanceCalc.filter(l, query: 'kopi').map((t) => t.id), ['3']);
      expect(FinanceCalc.filter(l, query: 'MAKAN').length, 3);
      expect(FinanceCalc.filter(l, query: '30.000').map((t) => t.id), ['2']);
    });
    test('filter jenis, kategori, kantong, tanggal', () {
      expect(FinanceCalc.filter(l, type: TxnType.transfer).length, 1);
      expect(FinanceCalc.filter(l, categoryId: 'jajan').length, 1);
      expect(FinanceCalc.filter(l, walletId: 'bank').length, 2); // gaji + transfer keluar
      expect(FinanceCalc.filter(l, from: DateTime(2026, 11, 3), to: DateTime(2026, 11, 3)).length, 2);
    });
    test('kata kunci yang tidak ada = kosong', () {
      expect(FinanceCalc.filter(l, query: 'zzzz'), isEmpty);
    });
  });

  group('anggaran (F16)', () {
    test('ambang status 80% dan 100%', () {
      expect(FinanceCalc.budgetStatus(0), BudgetStatus.safe);
      expect(FinanceCalc.budgetStatus(0.79), BudgetStatus.safe);
      expect(FinanceCalc.budgetStatus(0.8), BudgetStatus.warning);
      expect(FinanceCalc.budgetStatus(0.99), BudgetStatus.warning);
      expect(FinanceCalc.budgetStatus(1), BudgetStatus.over);
      expect(FinanceCalc.budgetStatus(1.5), BudgetStatus.over);
    });
    test('pemakaian anggaran bulan ini', () {
      final u = FinanceCalc.budgetUsages(l, today);
      final makan = u.firstWhere((x) => x.category.id == 'makan');
      expect(makan.used, 80000); // bulan lalu tidak ikut
      expect(makan.status, BudgetStatus.warning);
      expect(makan.remaining, 20000);
      final jajan = u.firstWhere((x) => x.category.id == 'jajan');
      expect(jajan.ratio, closeTo(0.8, 1e-9)); // 20.000 / 25.000 = tepat 80%
      expect(jajan.status, BudgetStatus.warning);
    });
  });

  group('laba rugi (F49)', () {
    test('pendapatan - HPP - operasional', () {
      final b = DummyData.business(today: today);
      final txns = [
        Txn(id: 'a', type: TxnType.income, amount: 1000000, walletId: 'w_kas', categoryId: 'b_penjualan', date: today),
        Txn(id: 'b', type: TxnType.expense, amount: 300000, walletId: 'w_kas', categoryId: 'b_bahan', date: today),
        Txn(id: 'c', type: TxnType.expense, amount: 200000, walletId: 'w_kas', categoryId: 'b_sewa', date: today),
        Txn(id: 'd', type: TxnType.transfer, amount: 999999, walletId: 'w_kas', toWalletId: 'w_rek', date: today),
      ];
      final pl = FinanceCalc.profitLoss(b, txns);
      expect(pl.revenue, 1000000);
      expect(pl.cogs, 300000);
      expect(pl.operating, 200000);
      expect(pl.grossProfit, 700000);
      expect(pl.netProfit, 500000);
    });
  });

  group('insight (F43), perbandingan (F24), heatmap (F44)', () {
    test('rata-rata harian dan perkiraan saldo habis', () {
      final i = FinanceCalc.insight(l, today);
      expect(i.avgDaily, 33333); // 100.000 / 3 hari
      expect(i.runOutDay, isNull); // saldo 1,46 jt cukup sampai akhir bulan
      final boros = l.copyWith(wallets: [for (final w in l.wallets) w.copyWith(initialBalance: 0)]);
      // saldo = 0 + 500.000 - 140.000 = 360.000 -> habis dalam 10 hari -> tanggal 13
      expect(FinanceCalc.insight(boros, today).runOutDay, 13);
    });
    test('kenaikan kategori terbesar dibanding bulan lalu', () {
      final ch = FinanceCalc.biggestIncrease(l, today);
      expect(ch, isNotNull);
      expect(ch!.category.id, 'makan');
      expect(ch.before, 40000);
      expect(ch.now, 80000);
      expect(ch.percent, closeTo(1.0, 1e-9));
    });
    test('level heatmap 0..4', () {
      final levels = FinanceCalc.heatmapLevels(l.txns, today);
      expect(levels.length, 30);
      expect(levels[0], 0); // 1 Nov hanya pemasukan
      expect(levels[1], 4); // 2 Nov = 50.000 (maksimum)
      expect(levels[2], 4); // 3 Nov = 50.000
      expect(levels[10], 0);
    });
    test('bulan tanpa pengeluaran = semua 0', () {
      expect(FinanceCalc.heatmapLevels(l.txns, DateTime(2026, 5)).every((v) => v == 0), isTrue);
    });
  });
}
