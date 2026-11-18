/// Model data Ledgr (requirement bagian 7.5).
///
/// Model ini dipetakan ke tabel drift (`data/local/database.dart`) dan
/// tabel Supabase (`supabase/schema.sql`).
/// Ikon disimpan sebagai `iconKey` (string) dan warna sebagai `int` ARGB
/// supaya mudah disimpan di database.
library;

enum BookMode { personal, business }

enum TxnType { income, expense, transfer }

enum WalletType { cash, bank, ewallet, other }

/// Kelompok biaya khusus mode Usaha, dipakai laporan laba rugi.
/// cogs = harga pokok penjualan (bahan baku), operating = biaya operasional.
enum CostGroup { cogs, operating }

/// "Buku": satu set data terpisah, misalnya "Pribadi" atau "Warung Kopi" (F48).
class Book {
  const Book({required this.id, required this.name, required this.mode, required this.ownerName});
  final String id;
  final String name;
  final BookMode mode;

  /// Nama panggilan pemilik, untuk sapaan di beranda.
  final String ownerName;

  bool get isBusiness => mode == BookMode.business;
}

/// Dompet / "kantong" (F10).
class Wallet {
  const Wallet({
    required this.id,
    required this.name,
    required this.type,
    required this.iconKey,
    required this.color,
    required this.initialBalance,
  });
  final String id;
  final String name;
  final WalletType type;
  final String iconKey;
  final int color;
  final int initialBalance;

  Wallet copyWith({String? name, WalletType? type, String? iconKey, int? color, int? initialBalance}) => Wallet(
    id: id,
    name: name ?? this.name,
    type: type ?? this.type,
    iconKey: iconKey ?? this.iconKey,
    color: color ?? this.color,
    initialBalance: initialBalance ?? this.initialBalance,
  );
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.type,
    required this.iconKey,
    required this.color,
    this.group,
  });
  final String id;
  final String name;

  /// Hanya [TxnType.income] atau [TxnType.expense].
  final TxnType type;
  final String iconKey;
  final int color;
  final CostGroup? group;

  Category copyWith({String? name, String? iconKey, int? color, CostGroup? group, bool clearGroup = false}) => Category(
    id: id,
    name: name ?? this.name,
    type: type,
    iconKey: iconKey ?? this.iconKey,
    color: color ?? this.color,
    group: clearGroup ? null : (group ?? this.group),
  );
}

/// Satu transaksi. Untuk transfer: [walletId] = asal, [toWalletId] = tujuan,
/// dan [categoryId] null.
class Txn {
  const Txn({
    required this.id,
    required this.type,
    required this.amount,
    required this.walletId,
    required this.date,
    this.toWalletId,
    this.categoryId,
    this.note = '',
  });
  final String id;
  final TxnType type;

  /// Selalu positif. Arah uang ditentukan oleh [type].
  final int amount;
  final String walletId;
  final String? toWalletId;
  final String? categoryId;
  final DateTime date;
  final String note;

  Txn copyWith({
    TxnType? type,
    int? amount,
    String? walletId,
    String? toWalletId,
    String? categoryId,
    DateTime? date,
    String? note,
    bool clearCategory = false,
    bool clearToWallet = false,
  }) => Txn(
    id: id,
    type: type ?? this.type,
    amount: amount ?? this.amount,
    walletId: walletId ?? this.walletId,
    toWalletId: clearToWallet ? null : (toWalletId ?? this.toWalletId),
    categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
    date: date ?? this.date,
    note: note ?? this.note,
  );
}

/// Anggaran bulanan per kategori (F16).
class Budget {
  const Budget({required this.id, required this.categoryId, required this.limit});
  final String id;
  final String categoryId;
  final int limit;

  Budget copyWith({String? categoryId, int? limit}) =>
      Budget(id: id, categoryId: categoryId ?? this.categoryId, limit: limit ?? this.limit);
}

/// Target tabungan (F18).
class SavingGoal {
  const SavingGoal({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.target,
    required this.saved,
    this.deadline,
  });
  final String id;
  final String name;
  final String iconKey;
  final int target;
  final int saved;
  final DateTime? deadline;

  double get progress => target <= 0 ? 0 : (saved / target).clamp(0, 1).toDouble();

  SavingGoal copyWith({
    String? name,
    String? iconKey,
    int? target,
    int? saved,
    DateTime? deadline,
    bool clearDeadline = false,
  }) => SavingGoal(
    id: id,
    name: name ?? this.name,
    iconKey: iconKey ?? this.iconKey,
    target: target ?? this.target,
    saved: saved ?? this.saved,
    deadline: clearDeadline ? null : (deadline ?? this.deadline),
  );
}

/// Utang-piutang (F19). [owedToMe] true = piutang (orang lain berutang ke saya).
class Debt {
  const Debt({
    required this.id,
    required this.person,
    required this.amount,
    required this.owedToMe,
    this.dueDate,
    this.paid = false,
  });
  final String id;
  final String person;
  final int amount;
  final bool owedToMe;
  final DateTime? dueDate;
  final bool paid;

  Debt copyWith({
    String? person,
    int? amount,
    bool? owedToMe,
    DateTime? dueDate,
    bool clearDueDate = false,
    bool? paid,
  }) => Debt(
    id: id,
    person: person ?? this.person,
    amount: amount ?? this.amount,
    owedToMe: owedToMe ?? this.owedToMe,
    dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
    paid: paid ?? this.paid,
  );
}

/// Seluruh isi satu buku. Immutable: setiap perubahan membuat objek baru.
class Ledger {
  const Ledger({
    required this.book,
    required this.wallets,
    required this.categories,
    required this.txns,
    required this.budgets,
    required this.goals,
    required this.debts,
  });

  final Book book;
  final List<Wallet> wallets;
  final List<Category> categories;
  final List<Txn> txns;
  final List<Budget> budgets;
  final List<SavingGoal> goals;
  final List<Debt> debts;

  Category? categoryById(String? id) {
    if (id == null) return null;
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Wallet? walletById(String? id) {
    if (id == null) return null;
    for (final w in wallets) {
      if (w.id == id) return w;
    }
    return null;
  }

  Txn? txnById(String id) {
    for (final t in txns) {
      if (t.id == id) return t;
    }
    return null;
  }

  Ledger copyWith({
    Book? book,
    List<Wallet>? wallets,
    List<Category>? categories,
    List<Txn>? txns,
    List<Budget>? budgets,
    List<SavingGoal>? goals,
    List<Debt>? debts,
  }) => Ledger(
    book: book ?? this.book,
    wallets: wallets ?? this.wallets,
    categories: categories ?? this.categories,
    txns: txns ?? this.txns,
    budgets: budgets ?? this.budgets,
    goals: goals ?? this.goals,
    debts: debts ?? this.debts,
  );
}
