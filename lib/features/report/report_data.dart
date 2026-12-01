import '../../core/utils/date_fmt.dart';
import '../../data/finance_calc.dart';
import '../../data/models.dart';

/// Pilihan periode laporan PDF (F23 + F25).
enum ReportPeriod { thisMonth, lastMonth, last3Months, thisYear }

/// Rentang tanggal [start, end) dan judul satu periode laporan.
class ReportRange {
  const ReportRange(this.start, this.end, this.label, {required this.monthly});
  final DateTime start;
  final DateTime end;
  final String label;

  /// true = satu bulan (grafik per minggu); false = beberapa bulan (grafik per bulan).
  final bool monthly;

  factory ReportRange.of(ReportPeriod p, DateTime today) {
    final m = DateTime(today.year, today.month);
    return switch (p) {
      ReportPeriod.thisMonth => ReportRange(m, DateTime(m.year, m.month + 1), formatMonthYear(m), monthly: true),
      ReportPeriod.lastMonth => () {
        final prev = DateTime(m.year, m.month - 1);
        return ReportRange(prev, m, formatMonthYear(prev), monthly: true);
      }(),
      ReportPeriod.last3Months => () {
        final first = DateTime(m.year, m.month - 2);
        return ReportRange(
          first,
          DateTime(m.year, m.month + 1),
          '${kMonthShort[first.month - 1]} ${first.year} - ${kMonthShort[m.month - 1]} ${m.year}',
          monthly: false,
        );
      }(),
      ReportPeriod.thisYear => ReportRange(DateTime(m.year), DateTime(m.year + 1), 'Tahun ${m.year}', monthly: false),
    };
  }
}

String reportPeriodLabel(ReportPeriod p) => switch (p) {
  ReportPeriod.thisMonth => 'Bulan ini',
  ReportPeriod.lastMonth => 'Bulan lalu',
  ReportPeriod.last3Months => '3 bulan terakhir',
  ReportPeriod.thisYear => 'Tahun ini',
};

/// Satu baris saldo kantong di laporan.
class WalletLine {
  const WalletLine(this.name, this.balance);
  final String name;
  final int balance;
}

/// Semua angka yang dicetak di laporan PDF. Dihitung dari [FinanceCalc]
/// (fungsi yang sama dengan layar Statistik), jadi angkanya pasti sama.
class ReportData {
  ReportData._({
    required this.book,
    required this.range,
    required this.generatedAt,
    required this.income,
    required this.expense,
    required this.expenseByCategory,
    required this.incomeByCategory,
    required this.flow,
    required this.wallets,
    required this.totalBalance,
    required this.txns,
    required this.categoryName,
    required this.walletName,
    this.profitLoss,
  });

  factory ReportData.build(Ledger l, ReportRange range, DateTime now) {
    final txns = FinanceCalc.inRange(l.txns, range.start, range.end).toList()..sort((a, b) => a.date.compareTo(b.date));
    final flow = range.monthly
        ? FinanceCalc.weeklyFlowInMonth(txns, range.start)
        : [
            for (var d = range.start; d.isBefore(range.end); d = DateTime(d.year, d.month + 1))
              () {
                final inMonth = FinanceCalc.inMonth(txns, d);
                return FlowBucket(
                  kMonthShort[d.month - 1],
                  FinanceCalc.sumOf(inMonth, TxnType.income),
                  FinanceCalc.sumOf(inMonth, TxnType.expense),
                  sublabel: '${d.year}',
                );
              }(),
          ];
    return ReportData._(
      book: l.book,
      range: range,
      generatedAt: now,
      income: FinanceCalc.sumOf(txns, TxnType.income),
      expense: FinanceCalc.sumOf(txns, TxnType.expense),
      expenseByCategory: FinanceCalc.totalsByCategory(l, txns, TxnType.expense),
      incomeByCategory: FinanceCalc.totalsByCategory(l, txns, TxnType.income),
      flow: flow,
      wallets: [for (final w in l.wallets) WalletLine(w.name, FinanceCalc.walletBalance(l, w.id))],
      totalBalance: FinanceCalc.totalBalance(l),
      txns: txns,
      categoryName: {for (final c in l.categories) c.id: c.name},
      walletName: {for (final w in l.wallets) w.id: w.name},
      profitLoss: l.book.isBusiness ? FinanceCalc.profitLoss(l, txns) : null,
    );
  }

  final Book book;
  final ReportRange range;
  final DateTime generatedAt;
  final int income;
  final int expense;
  int get net => income - expense;
  final List<CategoryTotal> expenseByCategory;
  final List<CategoryTotal> incomeByCategory;
  final List<FlowBucket> flow;
  final List<WalletLine> wallets;

  /// Saldo semua kantong saat laporan dibuat (bukan hanya periode ini).
  final int totalBalance;

  /// Transaksi periode ini, urut dari yang paling lama.
  final List<Txn> txns;
  final Map<String, String> categoryName;
  final Map<String, String> walletName;

  /// Hanya untuk buku mode Usaha (F49).
  final ProfitLoss? profitLoss;

  /// Keterangan satu transaksi untuk tabel: kategori, atau "Transfer A → B".
  String describe(Txn t) => t.type == TxnType.transfer
      ? 'Transfer ke ${walletName[t.toWalletId] ?? '-'}'
      : (categoryName[t.categoryId] ?? 'Tanpa kategori');

  /// Nama file PDF, misal "Ledgr_Pribadi_November_2026.pdf".
  String get fileName {
    final safe = '${book.name}_${range.label}'.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    return 'Ledgr_$safe.pdf';
  }
}
