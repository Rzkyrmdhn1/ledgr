import 'dart:math';

import 'models.dart';

/// Data contoh untuk prototype minggu 1.
///
/// Dibuat deterministik (Random dengan seed tetap) dan relatif terhadap
/// [today], supaya hasilnya sama setiap kali dijalankan dan bisa diuji.
/// Semua nama dan angka di sini fiktif.
class DummyData {
  const DummyData._();

  // ---------- Kategori bawaan (F13) ----------

  static const List<Category> personalCategories = [
    Category(id: 'c_makan', name: 'Makan', type: TxnType.expense, iconKey: 'makan', color: 0xFFFF8A4C),
    Category(id: 'c_transport', name: 'Transport', type: TxnType.expense, iconKey: 'transport', color: 0xFF4C9AFF),
    Category(id: 'c_kos', name: 'Kos', type: TxnType.expense, iconKey: 'kos', color: 0xFF8B5CF6),
    Category(id: 'c_jajan', name: 'Jajan', type: TxnType.expense, iconKey: 'jajan', color: 0xFFF472B6),
    Category(id: 'c_belanja', name: 'Belanja', type: TxnType.expense, iconKey: 'belanja', color: 0xFF22C55E),
    Category(id: 'c_pendidikan', name: 'Pendidikan', type: TxnType.expense, iconKey: 'pendidikan', color: 0xFF06B6D4),
    Category(id: 'c_hiburan', name: 'Hiburan', type: TxnType.expense, iconKey: 'hiburan', color: 0xFFEAB308),
    Category(id: 'c_kesehatan', name: 'Kesehatan', type: TxnType.expense, iconKey: 'kesehatan', color: 0xFFEF4444),
    Category(id: 'c_tagihan', name: 'Tagihan', type: TxnType.expense, iconKey: 'tagihan', color: 0xFF64748B),
    Category(id: 'c_uangsaku', name: 'Uang saku', type: TxnType.income, iconKey: 'uang_saku', color: 0xFF10B981),
    Category(id: 'c_gaji', name: 'Gaji', type: TxnType.income, iconKey: 'gaji', color: 0xFF14B8A6),
    Category(id: 'c_freelance', name: 'Freelance', type: TxnType.income, iconKey: 'freelance', color: 0xFF6366F1),
    Category(id: 'c_lain_in', name: 'Lainnya', type: TxnType.income, iconKey: 'lainnya', color: 0xFF94A3B8),
  ];

  static const List<Category> businessCategories = [
    Category(id: 'b_penjualan', name: 'Penjualan', type: TxnType.income, iconKey: 'penjualan', color: 0xFF10B981),
    Category(id: 'b_jasa', name: 'Jasa', type: TxnType.income, iconKey: 'jasa', color: 0xFF14B8A6),
    Category(
      id: 'b_bahan',
      name: 'Bahan baku',
      type: TxnType.expense,
      iconKey: 'bahan',
      color: 0xFFFF8A4C,
      group: CostGroup.cogs,
    ),
    Category(
      id: 'b_karyawan',
      name: 'Gaji karyawan',
      type: TxnType.expense,
      iconKey: 'karyawan',
      color: 0xFF8B5CF6,
      group: CostGroup.operating,
    ),
    Category(
      id: 'b_sewa',
      name: 'Sewa',
      type: TxnType.expense,
      iconKey: 'sewa',
      color: 0xFF4C9AFF,
      group: CostGroup.operating,
    ),
    Category(
      id: 'b_listrik',
      name: 'Listrik & air',
      type: TxnType.expense,
      iconKey: 'listrik',
      color: 0xFFEAB308,
      group: CostGroup.operating,
    ),
    Category(
      id: 'b_ongkir',
      name: 'Ongkir',
      type: TxnType.expense,
      iconKey: 'ongkir',
      color: 0xFF06B6D4,
      group: CostGroup.operating,
    ),
    Category(
      id: 'b_promosi',
      name: 'Promosi',
      type: TxnType.expense,
      iconKey: 'promosi',
      color: 0xFFF472B6,
      group: CostGroup.operating,
    ),
    Category(id: 'b_lain_in', name: 'Lainnya', type: TxnType.income, iconKey: 'lainnya', color: 0xFF94A3B8),
  ];

  static List<Category> categoriesFor(BookMode mode) =>
      mode == BookMode.business ? businessCategories : personalCategories;

  // ---------- Buku kosong (untuk mencoba empty state, F37) ----------

  static Ledger empty({
    required BookMode mode,
    required String ownerName,
    required String bookName,
    required String walletName,
    required int initialBalance,
  }) {
    return Ledger(
      book: Book(id: mode == BookMode.business ? 'book_2' : 'book_1', name: bookName, mode: mode, ownerName: ownerName),
      wallets: [
        Wallet(
          id: 'w_1',
          name: walletName,
          type: WalletType.cash,
          iconKey: 'cash',
          color: 0xFF22C55E,
          initialBalance: initialBalance,
        ),
      ],
      categories: categoriesFor(mode),
      txns: const [],
      budgets: const [],
      goals: const [],
      debts: const [],
    );
  }

  // ---------- Buku pribadi berisi contoh ----------

  static Ledger personal({required DateTime today, String ownerName = 'Rizki', String bookName = 'Keuanganku'}) {
    final rnd = Random(42);
    final txns = <Txn>[];
    var n = 0;
    void add(TxnType type, int amount, String wallet, DateTime date, {String? cat, String? to, String note = ''}) {
      if (date.isAfter(today)) return; // tidak ada transaksi di masa depan
      txns.add(
        Txn(
          id: 't${++n}',
          type: type,
          amount: amount,
          walletId: wallet,
          toWalletId: to,
          categoryId: cat,
          date: date,
          note: note,
        ),
      );
    }

    int round500(int v) => (v ~/ 500) * 500;

    // 60 hari ke belakang, supaya ada data bulan ini dan bulan lalu.
    for (var back = 60; back >= 0; back--) {
      final d = DateTime(today.year, today.month, today.day).subtract(Duration(days: back));
      if (d.day == 1) {
        add(
          TxnType.income,
          1500000,
          'w_bank',
          d.add(const Duration(hours: 8)),
          cat: 'c_uangsaku',
          note: 'Kiriman bulanan',
        );
      }
      if (d.day == 2) {
        add(TxnType.expense, 600000, 'w_bank', d.add(const Duration(hours: 10)), cat: 'c_kos', note: 'Bayar kos');
      }
      if (d.day == 15) {
        add(
          TxnType.income,
          350000,
          'w_ewallet',
          d.add(const Duration(hours: 16)),
          cat: 'c_freelance',
          note: 'Desain poster',
        );
      }
      if (d.day == 20) {
        add(TxnType.expense, 85000, 'w_ewallet', d.add(const Duration(hours: 9)), cat: 'c_tagihan', note: 'Paket data');
      }
      // Makan siang dan makan malam.
      add(
        TxnType.expense,
        round500(15000 + rnd.nextInt(15000)),
        d.day.isEven ? 'w_cash' : 'w_ewallet',
        d.add(const Duration(hours: 12, minutes: 15)),
        cat: 'c_makan',
        note: 'Makan siang',
      );
      if (rnd.nextDouble() < 0.8) {
        add(
          TxnType.expense,
          round500(12000 + rnd.nextInt(20000)),
          'w_ewallet',
          d.add(const Duration(hours: 19, minutes: 5)),
          cat: 'c_makan',
          note: 'Makan malam',
        );
      }
      if (rnd.nextDouble() < 0.45) {
        add(
          TxnType.expense,
          round500(8000 + rnd.nextInt(17000)),
          'w_ewallet',
          d.add(const Duration(hours: 15, minutes: 30)),
          cat: 'c_jajan',
          note: 'Kopi susu',
        );
      }
      if (rnd.nextDouble() < 0.35) {
        add(
          TxnType.expense,
          round500(5000 + rnd.nextInt(15000)),
          'w_ewallet',
          d.add(const Duration(hours: 7, minutes: 40)),
          cat: 'c_transport',
          note: 'Ojek ke kampus',
        );
      }
      if (d.weekday == DateTime.saturday) {
        add(
          TxnType.expense,
          round500(60000 + rnd.nextInt(90000)),
          'w_bank',
          d.add(const Duration(hours: 11)),
          cat: 'c_belanja',
          note: 'Belanja mingguan',
        );
        add(
          TxnType.transfer,
          250000,
          'w_bank',
          d.add(const Duration(hours: 10, minutes: 30)),
          to: 'w_ewallet',
          note: 'Top up e-wallet',
        );
      }
      if (d.weekday == DateTime.sunday && rnd.nextDouble() < 0.6) {
        add(
          TxnType.expense,
          round500(25000 + rnd.nextInt(50000)),
          'w_ewallet',
          d.add(const Duration(hours: 20)),
          cat: 'c_hiburan',
          note: 'Nonton bareng',
        );
      }
      if (d.day == 10) {
        add(
          TxnType.expense,
          45000,
          'w_cash',
          d.add(const Duration(hours: 13)),
          cat: 'c_pendidikan',
          note: 'Fotokopi modul',
        );
      }
      if (d.weekday == DateTime.wednesday) {
        add(TxnType.transfer, 100000, 'w_bank', d.add(const Duration(hours: 9)), to: 'w_cash', note: 'Tarik tunai');
      }
    }

    return Ledger(
      book: Book(id: 'book_1', name: bookName, mode: BookMode.personal, ownerName: ownerName),
      wallets: const [
        Wallet(
          id: 'w_cash',
          name: 'Tunai',
          type: WalletType.cash,
          iconKey: 'cash',
          color: 0xFF22C55E,
          initialBalance: 400000,
        ),
        Wallet(
          id: 'w_bank',
          name: 'Rekening Bank',
          type: WalletType.bank,
          iconKey: 'bank',
          color: 0xFF4C6FFF,
          initialBalance: 2750000,
        ),
        Wallet(
          id: 'w_ewallet',
          name: 'E-wallet',
          type: WalletType.ewallet,
          iconKey: 'ewallet',
          color: 0xFF00B8D9,
          initialBalance: 250000,
        ),
      ],
      categories: personalCategories,
      txns: _sortedDesc(txns),
      budgets: const [
        Budget(id: 'bg_1', categoryId: 'c_makan', limit: 1200000),
        Budget(id: 'bg_2', categoryId: 'c_jajan', limit: 150000),
        Budget(id: 'bg_3', categoryId: 'c_transport', limit: 150000),
        Budget(id: 'bg_4', categoryId: 'c_hiburan', limit: 150000),
        Budget(id: 'bg_5', categoryId: 'c_belanja', limit: 500000),
      ],
      goals: [
        SavingGoal(
          id: 'g_1',
          name: 'Laptop baru',
          iconKey: 'laptop',
          target: 8000000,
          saved: 2350000,
          deadline: DateTime(today.year, today.month + 5, 1),
        ),
        const SavingGoal(id: 'g_2', name: 'Dana darurat', iconKey: 'darurat', target: 3000000, saved: 1200000),
        SavingGoal(
          id: 'g_3',
          name: 'Liburan akhir tahun',
          iconKey: 'liburan',
          target: 1500000,
          saved: 900000,
          deadline: DateTime(today.year, 12, 20),
        ),
      ],
      debts: [
        Debt(id: 'd_1', person: 'Andi', amount: 50000, owedToMe: true, dueDate: dateOnlyAdd(today, 3)),
        Debt(id: 'd_2', person: 'Budi', amount: 120000, owedToMe: false, dueDate: dateOnlyAdd(today, 5)),
        const Debt(id: 'd_3', person: 'Sari', amount: 30000, owedToMe: true, paid: true),
      ],
    );
  }

  // ---------- Buku usaha berisi contoh ----------

  static Ledger business({required DateTime today, String ownerName = 'Rizki', String bookName = 'Kedai Kopi'}) {
    final rnd = Random(7);
    final txns = <Txn>[];
    var n = 0;
    void add(TxnType type, int amount, String wallet, DateTime date, {String? cat, String? to, String note = ''}) {
      if (date.isAfter(today)) return;
      txns.add(
        Txn(
          id: 'u${++n}',
          type: type,
          amount: amount,
          walletId: wallet,
          toWalletId: to,
          categoryId: cat,
          date: date,
          note: note,
        ),
      );
    }

    int round1000(int v) => (v ~/ 1000) * 1000;

    for (var back = 60; back >= 0; back--) {
      final d = DateTime(today.year, today.month, today.day).subtract(Duration(days: back));
      // Penjualan harian (tunai dan QRIS/e-wallet).
      add(
        TxnType.income,
        round1000(250000 + rnd.nextInt(450000)),
        'w_kas',
        d.add(const Duration(hours: 17)),
        cat: 'b_penjualan',
        note: 'Penjualan tunai',
      );
      add(
        TxnType.income,
        round1000(80000 + rnd.nextInt(220000)),
        'w_ewu',
        d.add(const Duration(hours: 17, minutes: 10)),
        cat: 'b_penjualan',
        note: 'Penjualan QRIS',
      );
      if (d.day % 3 == 0) {
        add(
          TxnType.expense,
          round1000(150000 + rnd.nextInt(250000)),
          'w_kas',
          d.add(const Duration(hours: 7)),
          cat: 'b_bahan',
          note: 'Beli biji kopi & susu',
        );
      }
      if (d.day == 1) {
        add(TxnType.expense, 1000000, 'w_rek', d.add(const Duration(hours: 9)), cat: 'b_sewa', note: 'Sewa tempat');
      }
      if (d.day == 5) {
        add(
          TxnType.expense,
          275000,
          'w_rek',
          d.add(const Duration(hours: 10)),
          cat: 'b_listrik',
          note: 'Token listrik',
        );
      }
      if (d.day == 25) {
        add(
          TxnType.expense,
          1500000,
          'w_rek',
          d.add(const Duration(hours: 16)),
          cat: 'b_karyawan',
          note: 'Gaji barista',
        );
      }
      if (d.weekday == DateTime.monday) {
        add(
          TxnType.expense,
          50000,
          'w_ewu',
          d.add(const Duration(hours: 11)),
          cat: 'b_promosi',
          note: 'Iklan media sosial',
        );
        add(
          TxnType.transfer,
          1000000,
          'w_kas',
          d.add(const Duration(hours: 18)),
          to: 'w_rek',
          note: 'Setor kas ke rekening',
        );
      }
      if (rnd.nextDouble() < 0.2) {
        add(
          TxnType.expense,
          round1000(10000 + rnd.nextInt(20000)),
          'w_ewu',
          d.add(const Duration(hours: 14)),
          cat: 'b_ongkir',
          note: 'Kirim pesanan',
        );
      }
      if (d.day == 12) {
        add(TxnType.income, 400000, 'w_rek', d.add(const Duration(hours: 13)), cat: 'b_jasa', note: 'Katering rapat');
      }
    }

    return Ledger(
      book: Book(id: 'book_2', name: bookName, mode: BookMode.business, ownerName: ownerName),
      wallets: const [
        Wallet(
          id: 'w_kas',
          name: 'Kas toko',
          type: WalletType.cash,
          iconKey: 'cash',
          color: 0xFF22C55E,
          initialBalance: 500000,
        ),
        Wallet(
          id: 'w_rek',
          name: 'Rekening usaha',
          type: WalletType.bank,
          iconKey: 'bank',
          color: 0xFF4C6FFF,
          initialBalance: 3000000,
        ),
        Wallet(
          id: 'w_ewu',
          name: 'E-wallet usaha',
          type: WalletType.ewallet,
          iconKey: 'ewallet',
          color: 0xFF00B8D9,
          initialBalance: 200000,
        ),
      ],
      categories: businessCategories,
      txns: _sortedDesc(txns),
      budgets: const [
        Budget(id: 'bb_1', categoryId: 'b_bahan', limit: 3500000),
        Budget(id: 'bb_2', categoryId: 'b_promosi', limit: 250000),
        Budget(id: 'bb_3', categoryId: 'b_ongkir', limit: 150000),
      ],
      goals: const [
        SavingGoal(id: 'bg_1', name: 'Mesin espresso baru', iconKey: 'bahan', target: 6000000, saved: 1750000),
      ],
      debts: [
        Debt(id: 'bd_1', person: 'Supplier susu', amount: 750000, owedToMe: false, dueDate: dateOnlyAdd(today, 7)),
        Debt(id: 'bd_2', person: 'Pelanggan katering', amount: 200000, owedToMe: true, dueDate: dateOnlyAdd(today, 2)),
      ],
    );
  }

  static DateTime dateOnlyAdd(DateTime d, int days) => DateTime(d.year, d.month, d.day).add(Duration(days: days));

  static List<Txn> _sortedDesc(List<Txn> list) => [...list]..sort((a, b) => b.date.compareTo(a.date));
}
