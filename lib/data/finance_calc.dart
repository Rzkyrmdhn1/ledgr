import '../core/utils/date_fmt.dart';
import 'models.dart';

/// Semua perhitungan keuangan Ledgr dalam bentuk fungsi murni (tanpa UI),
/// supaya bisa diuji dengan unit test dan dipakai ulang di minggu 2.
class FinanceCalc {
  const FinanceCalc._();

  // ---------------- Saldo (F11) ----------------

  /// Saldo satu kantong = saldo awal + pemasukan - pengeluaran
  /// - transfer keluar + transfer masuk.
  static int walletBalance(Ledger l, String walletId) {
    final wallet = l.walletById(walletId);
    if (wallet == null) return 0;
    var balance = wallet.initialBalance;
    for (final t in l.txns) {
      switch (t.type) {
        case TxnType.income:
          if (t.walletId == walletId) balance += t.amount;
        case TxnType.expense:
          if (t.walletId == walletId) balance -= t.amount;
        case TxnType.transfer:
          if (t.walletId == walletId) balance -= t.amount;
          if (t.toWalletId == walletId) balance += t.amount;
      }
    }
    return balance;
  }

  /// Total semua kantong. Transfer saling meniadakan, jadi tidak mengubah total.
  static int totalBalance(Ledger l) => l.wallets.fold(0, (sum, w) => sum + walletBalance(l, w.id));

  // ---------------- Periode ----------------

  /// Transaksi di rentang [start, end) (end eksklusif).
  static Iterable<Txn> inRange(Iterable<Txn> txns, DateTime start, DateTime end) =>
      txns.where((t) => !t.date.isBefore(start) && t.date.isBefore(end));

  static DateTime monthStart(DateTime d) => DateTime(d.year, d.month);
  static DateTime nextMonthStart(DateTime d) => DateTime(d.year, d.month + 1);

  static Iterable<Txn> inMonth(Iterable<Txn> txns, DateTime anyDayInMonth) =>
      inRange(txns, monthStart(anyDayInMonth), nextMonthStart(anyDayInMonth));

  /// Jumlah pemasukan atau pengeluaran. Transfer tidak dihitung (F03).
  static int sumOf(Iterable<Txn> txns, TxnType type) {
    assert(type != TxnType.transfer);
    return txns.where((t) => t.type == type).fold(0, (s, t) => s + t.amount);
  }

  // ---------------- Kategori & grafik (F21, F22) ----------------

  /// Total per kategori untuk jenis tertentu, urut dari terbesar.
  static List<CategoryTotal> totalsByCategory(Ledger l, Iterable<Txn> txns, TxnType type) {
    final map = <String, int>{};
    for (final t in txns) {
      if (t.type != type || t.categoryId == null) continue;
      map[t.categoryId!] = (map[t.categoryId!] ?? 0) + t.amount;
    }
    final total = map.values.fold(0, (a, b) => a + b);
    final list = <CategoryTotal>[];
    map.forEach((id, amount) {
      final c = l.categoryById(id);
      if (c != null) list.add(CategoryTotal(c, amount, total == 0 ? 0 : amount / total));
    });
    list.sort((a, b) => b.amount.compareTo(a.amount));
    return list;
  }

  /// Pemasukan dan pengeluaran per hari untuk [days] hari terakhir (termasuk hari ini).
  static List<FlowBucket> dailyFlow(Iterable<Txn> txns, DateTime today, int days) {
    final end = dateOnly(today);
    return [
      for (var i = days - 1; i >= 0; i--)
        _bucket(
          txns,
          end.subtract(Duration(days: i)),
          end.subtract(Duration(days: i - 1)),
          kWeekdayShort[end.subtract(Duration(days: i)).weekday - 1],
        ),
    ];
  }

  /// Arus kas per minggu dalam satu bulan (Minggu ke-1..5).
  static List<FlowBucket> weeklyFlowInMonth(Iterable<Txn> txns, DateTime month) {
    final start = monthStart(month);
    final days = daysInMonth(month.year, month.month);
    final buckets = <FlowBucket>[];
    for (var w = 0; w * 7 < days; w++) {
      final s = start.add(Duration(days: w * 7));
      var e = start.add(Duration(days: (w + 1) * 7));
      final monthEnd = nextMonthStart(month);
      if (e.isAfter(monthEnd)) e = monthEnd;
      buckets.add(_bucket(txns, s, e, 'M${w + 1}'));
    }
    return buckets;
  }

  /// Arus kas per bulan dalam satu tahun.
  static List<FlowBucket> monthlyFlowInYear(Iterable<Txn> txns, int year) => [
    for (var m = 1; m <= 12; m++) _bucket(txns, DateTime(year, m), DateTime(year, m + 1), kMonthShort[m - 1]),
  ];

  static FlowBucket _bucket(Iterable<Txn> txns, DateTime start, DateTime end, String label) {
    final r = inRange(txns, start, end);
    return FlowBucket(label, sumOf(r, TxnType.income), sumOf(r, TxnType.expense));
  }

  // ---------------- Riwayat (F05, F06) ----------------

  /// Mengelompokkan transaksi per hari (terbaru dulu) dengan total bersih harian.
  static List<DayGroup> groupByDay(Iterable<Txn> txns) {
    final sorted = [...txns]..sort((a, b) => b.date.compareTo(a.date));
    final groups = <DayGroup>[];
    for (final t in sorted) {
      final day = dateOnly(t.date);
      if (groups.isEmpty || groups.last.day != day) {
        groups.add(DayGroup(day, []));
      }
      groups.last.txns.add(t);
    }
    return groups;
  }

  /// Pencarian dan filter riwayat.
  /// [query] dicocokkan ke catatan, nama kategori, nama kantong, dan nominal (tanpa titik).
  static List<Txn> filter(
    Ledger l, {
    String query = '',
    TxnType? type,
    String? categoryId,
    String? walletId,
    DateTime? from,
    DateTime? to,
  }) {
    final q = query.trim().toLowerCase();
    final qDigits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return l.txns.where((t) {
      if (type != null && t.type != type) return false;
      if (categoryId != null && t.categoryId != categoryId) return false;
      if (walletId != null && t.walletId != walletId && t.toWalletId != walletId) return false;
      if (from != null && t.date.isBefore(dateOnly(from))) return false;
      if (to != null && !t.date.isBefore(dateOnly(to).add(const Duration(days: 1)))) return false;
      if (q.isEmpty) return true;
      final cat = l.categoryById(t.categoryId)?.name.toLowerCase() ?? '';
      final wallet = l.walletById(t.walletId)?.name.toLowerCase() ?? '';
      if (t.note.toLowerCase().contains(q) || cat.contains(q) || wallet.contains(q)) return true;
      return qDigits.isNotEmpty && qDigits == q.replaceAll('.', '') && t.amount.toString().contains(qDigits);
    }).toList();
  }

  // ---------------- Anggaran (F16) ----------------

  static BudgetStatus budgetStatus(double ratio) {
    if (ratio >= 1) return BudgetStatus.over;
    if (ratio >= 0.8) return BudgetStatus.warning;
    return BudgetStatus.safe;
  }

  static List<BudgetUsage> budgetUsages(Ledger l, DateTime month) {
    final monthTxns = inMonth(l.txns, month).toList();
    return [
      for (final b in l.budgets)
        if (l.categoryById(b.categoryId) case final c?)
          () {
            final used = monthTxns
                .where((t) => t.type == TxnType.expense && t.categoryId == b.categoryId)
                .fold(0, (s, t) => s + t.amount);
            final ratio = b.limit <= 0 ? 0.0 : used / b.limit;
            return BudgetUsage(c, b.limit, used, ratio, budgetStatus(ratio));
          }(),
    ];
  }

  // ---------------- Laba rugi mode Usaha (F49) ----------------

  static ProfitLoss profitLoss(Ledger l, Iterable<Txn> txns) {
    var revenue = 0, cogs = 0, operating = 0;
    for (final t in txns) {
      if (t.type == TxnType.income) {
        revenue += t.amount;
      } else if (t.type == TxnType.expense) {
        final g = l.categoryById(t.categoryId)?.group;
        if (g == CostGroup.cogs) {
          cogs += t.amount;
        } else {
          operating += t.amount;
        }
      }
    }
    return ProfitLoss(revenue, cogs, operating);
  }

  // ---------------- Insight (F43) & perbandingan (F24) ----------------

  /// Insight sederhana berbasis ritme pengeluaran bulan ini.
  static Insight insight(Ledger l, DateTime today) {
    final monthTxns = inMonth(l.txns, today);
    final spent = sumOf(monthTxns, TxnType.expense);
    final daysPassed = today.day;
    final avgDaily = daysPassed == 0 ? 0 : spent ~/ daysPassed;
    final balance = totalBalance(l);
    final lastDay = daysInMonth(today.year, today.month);
    final daysLeft = lastDay - today.day;

    int? runOutDay;
    if (avgDaily > 0 && balance > 0) {
      final daysUntilZero = balance ~/ avgDaily;
      if (daysUntilZero < daysLeft) runOutDay = today.day + daysUntilZero;
    } else if (balance <= 0) {
      runOutDay = today.day;
    }
    return Insight(avgDaily: avgDaily, balance: balance, runOutDay: runOutDay, daysLeft: daysLeft);
  }

  /// Perubahan pengeluaran per kategori dibanding bulan lalu (sampai tanggal yang sama).
  /// Mengembalikan kategori dengan kenaikan persentase terbesar, atau null.
  static CategoryChange? biggestIncrease(Ledger l, DateTime today) {
    final thisStart = monthStart(today);
    final thisEnd = dateOnly(today).add(const Duration(days: 1));
    final prevStart = DateTime(today.year, today.month - 1);
    final prevDays = daysInMonth(prevStart.year, prevStart.month);
    final prevEnd = DateTime(prevStart.year, prevStart.month, today.day.clamp(1, prevDays) + 1);
    final now = totalsByCategory(l, inRange(l.txns, thisStart, thisEnd), TxnType.expense);
    final prev = {
      for (final c in totalsByCategory(l, inRange(l.txns, prevStart, prevEnd), TxnType.expense))
        c.category.id: c.amount,
    };
    CategoryChange? best;
    for (final c in now) {
      final before = prev[c.category.id];
      if (before == null || before == 0) continue;
      final pct = (c.amount - before) / before;
      if (pct > 0 && (best == null || pct > best.percent)) {
        best = CategoryChange(c.category, before, c.amount, pct);
      }
    }
    return best;
  }

  // ---------------- Heatmap (F44) ----------------

  /// Level intensitas 0..4 per tanggal dalam bulan (indeks 0 = tanggal 1).
  static List<int> heatmapLevels(Iterable<Txn> txns, DateTime month) {
    final days = daysInMonth(month.year, month.month);
    final totals = List<int>.filled(days, 0);
    for (final t in inMonth(txns, month)) {
      if (t.type == TxnType.expense) totals[t.date.day - 1] += t.amount;
    }
    final max = totals.fold(0, (a, b) => a > b ? a : b);
    if (max == 0) return List<int>.filled(days, 0);
    return [
      for (final v in totals)
        if (v == 0) 0 else (v / max * 4).ceil().clamp(1, 4),
    ];
  }
}

// ---------------- Tipe hasil perhitungan ----------------

class CategoryTotal {
  const CategoryTotal(this.category, this.amount, this.share);
  final Category category;
  final int amount;

  /// Porsi 0..1 dari total.
  final double share;
}

class FlowBucket {
  const FlowBucket(this.label, this.income, this.expense);
  final String label;
  final int income;
  final int expense;
}

class DayGroup {
  DayGroup(this.day, this.txns);
  final DateTime day;
  final List<Txn> txns;

  /// Pemasukan - pengeluaran hari itu (transfer diabaikan).
  int get net => txns.fold(0, (s, t) {
    if (t.type == TxnType.income) return s + t.amount;
    if (t.type == TxnType.expense) return s - t.amount;
    return s;
  });
}

enum BudgetStatus { safe, warning, over }

class BudgetUsage {
  const BudgetUsage(this.category, this.limit, this.used, this.ratio, this.status);
  final Category category;
  final int limit;
  final int used;
  final double ratio;
  final BudgetStatus status;
  int get remaining => limit - used;
}

class ProfitLoss {
  const ProfitLoss(this.revenue, this.cogs, this.operating);
  final int revenue;
  final int cogs;
  final int operating;
  int get grossProfit => revenue - cogs;
  int get netProfit => revenue - cogs - operating;
}

class Insight {
  const Insight({required this.avgDaily, required this.balance, required this.runOutDay, required this.daysLeft});
  final int avgDaily;
  final int balance;

  /// Tanggal (di bulan ini) saldo diperkirakan habis. Null = aman sampai akhir bulan.
  final int? runOutDay;
  final int daysLeft;
}

class CategoryChange {
  const CategoryChange(this.category, this.before, this.now, this.percent);
  final Category category;
  final int before;
  final int now;
  final double percent;
}
