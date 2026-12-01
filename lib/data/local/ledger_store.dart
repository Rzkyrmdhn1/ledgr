import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

import '../models.dart';
import 'database.dart';

/// Isi penyimpanan saat aplikasi dibuka: pengaturan + semua buku.
class StoredData {
  const StoredData({this.settings = const {}, this.books = const []});
  final Map<String, String> settings;
  final List<Ledger> books;

  static const empty = StoredData();
}

/// Kunci pengaturan yang disimpan.
abstract final class SettingKeys {
  static const themeMode = 'theme_mode';
  static const paletteId = 'palette_id';
  static const hideAmounts = 'hide_amounts';
  static const onboarded = 'onboarded';
  static const activeBookId = 'active_book_id';

  // Minggu 3: akun, backup, notifikasi, kunci aplikasi.
  /// Id akun pemilik data di HP ini (kosong = data tamu). Temuan audit T2.
  static const ownerUserId = 'owner_user_id';
  static const lastBackupAt = 'last_backup_at';
  static const autoBackup = 'auto_backup';

  /// 'true' kalau ada perubahan yang belum di-backup ke cloud.
  static const pendingBackup = 'pending_backup';
  static const reminderEnabled = 'reminder_enabled';
  static const reminderTime = 'reminder_time';
  static const budgetAlerts = 'budget_alerts';
  static const lockDelay = 'lock_delay_seconds';
}

/// Lapisan penyimpanan (repository pattern): UI dan state tidak tahu data
/// disimpan di mana. Implementasi: [DriftLedgerStore] (SQLite asli) dan
/// [MemoryLedgerStore] (memori, untuk test dan cadangan kalau database gagal dibuka).
abstract class LedgerStore {
  /// Membaca semua data saat aplikasi dibuka.
  Future<StoredData> load();

  Future<void> saveSetting(String key, String value);

  /// Menyimpan perubahan dari [before] ke [after] (buku yang sama), atau
  /// seluruh buku kalau [before] null / bukunya berbeda / belum pernah disimpan.
  Future<void> sync(Ledger? before, Ledger after);

  /// Mengganti SEMUA buku di perangkat dengan [books] (dipakai saat memulihkan
  /// backup cloud atau menghapus data dari HP saat keluar akun).
  Future<void> replaceAll(List<Ledger> books);

  /// Menunggu semua penulisan yang masih antre selesai (dipakai di test).
  Future<void> flush();

  Future<void> close();
}

// ---------------------------------------------------------------------------
// Penyimpanan memori (test)
// ---------------------------------------------------------------------------

class MemoryLedgerStore implements LedgerStore {
  MemoryLedgerStore([StoredData initial = StoredData.empty])
    : settings = {...initial.settings},
      books = {for (final b in initial.books) b.book.id: b};

  final Map<String, String> settings;
  final Map<String, Ledger> books;

  @override
  Future<StoredData> load() async => StoredData(settings: {...settings}, books: books.values.toList());

  @override
  Future<void> saveSetting(String key, String value) async => settings[key] = value;

  @override
  Future<void> sync(Ledger? before, Ledger after) async => books[after.book.id] = after;

  @override
  Future<void> replaceAll(List<Ledger> list) async => books
    ..clear()
    ..addEntries(list.map((b) => MapEntry(b.book.id, b)));

  @override
  Future<void> flush() async {}

  @override
  Future<void> close() async {}
}

// ---------------------------------------------------------------------------
// Penyimpanan SQLite (drift)
// ---------------------------------------------------------------------------

class DriftLedgerStore implements LedgerStore {
  DriftLedgerStore(this.db);

  final LedgrDatabase db;

  /// Buku yang sudah ada di database (supaya sinkron berikutnya cukup selisihnya).
  final _known = <String>{};

  /// Antrean penulisan: setiap penulisan menunggu yang sebelumnya selesai,
  /// sehingga urutan perubahan di database sama dengan urutan di aplikasi.
  Future<void> _queue = Future.value();

  /// Pesan galat penulisan terakhir (null kalau semua berhasil).
  Object? lastError;

  Future<void> _enqueue(Future<void> Function() job) {
    _queue = _queue.then((_) => job()).catchError((Object e, StackTrace st) {
      lastError = e;
      if (kDebugMode) debugPrint('[Ledgr] gagal menyimpan: $e');
    });
    return _queue;
  }

  @override
  Future<void> flush() => _queue;

  @override
  Future<void> close() async {
    await flush();
    await db.close();
  }

  // ---------- Baca ----------

  @override
  Future<StoredData> load() async {
    final settings = {for (final r in await db.select(db.settings).get()) r.key: r.value};
    final books = <Ledger>[];
    for (final b in await db.select(db.books).get()) {
      books.add(await _loadBook(b));
      _known.add(b.id);
    }
    return StoredData(settings: settings, books: books);
  }

  Future<Ledger> _loadBook(BookRow b) async {
    final id = b.id;
    final wallets =
        await (db.select(db.wallets)
              ..where((t) => t.bookId.equals(id))
              ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
            .get();
    final cats =
        await (db.select(db.categories)
              ..where((t) => t.bookId.equals(id))
              ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
            .get();
    final txns =
        await (db.select(db.txns)
              ..where((t) => t.bookId.equals(id))
              ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)]))
            .get();
    final budgets = await (db.select(db.budgets)..where((t) => t.bookId.equals(id))).get();
    final goals = await (db.select(db.goals)..where((t) => t.bookId.equals(id))).get();
    final debts = await (db.select(db.debts)..where((t) => t.bookId.equals(id))).get();
    return Ledger(
      book: Book(id: b.id, name: b.name, mode: BookMode.values.byName(b.mode), ownerName: b.ownerName),
      wallets: [for (final r in wallets) _wallet(r)],
      categories: [for (final r in cats) _category(r)],
      txns: [for (final r in txns) _txn(r)],
      budgets: [for (final r in budgets) Budget(id: r.id, categoryId: r.categoryId, limit: r.limitAmount)],
      goals: [
        for (final r in goals)
          SavingGoal(
            id: r.id,
            name: r.name,
            iconKey: r.iconKey,
            target: r.target,
            saved: r.saved,
            deadline: r.deadline,
          ),
      ],
      debts: [
        for (final r in debts)
          Debt(id: r.id, person: r.person, amount: r.amount, owedToMe: r.owedToMe, dueDate: r.dueDate, paid: r.paid),
      ],
    );
  }

  static Wallet _wallet(WalletRow r) => Wallet(
    id: r.id,
    name: r.name,
    type: WalletType.values.byName(r.type),
    iconKey: r.iconKey,
    color: r.color,
    initialBalance: r.initialBalance,
  );

  static Category _category(CategoryRow r) => Category(
    id: r.id,
    name: r.name,
    type: TxnType.values.byName(r.type),
    iconKey: r.iconKey,
    color: r.color,
    group: r.costGroup == null ? null : CostGroup.values.byName(r.costGroup!),
  );

  static Txn _txn(TxnRow r) => Txn(
    id: r.id,
    type: TxnType.values.byName(r.type),
    amount: r.amount,
    walletId: r.walletId,
    toWalletId: r.toWalletId,
    categoryId: r.categoryId,
    date: r.date,
    note: r.note,
  );

  // ---------- Tulis ----------

  @override
  Future<void> saveSetting(String key, String value) =>
      _enqueue(() => db.into(db.settings).insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value)));

  @override
  Future<void> replaceAll(List<Ledger> books) => _enqueue(() async {
    await db.transaction(() async {
      // Anak dulu, baru buku (tidak bergantung pada PRAGMA foreign_keys).
      for (final TableInfo<Table, Object?> table in [
        db.txns,
        db.budgets,
        db.goals,
        db.debts,
        db.wallets,
        db.categories,
        db.books,
      ]) {
        await db.delete(table).go();
      }
      for (final l in books) {
        await _writeBook(l.book);
        await _writeWallets(l.book.id, l.wallets);
        await _writeCategories(l.book.id, l.categories);
        await _writeBudgets(l.book.id, l.budgets);
        await _writeGoals(l.book.id, l.goals);
        await _writeDebts(l.book.id, l.debts);
        await db.batch((b) => b.insertAll(db.txns, [for (final t in l.txns) _txnRow(l.book.id, t)]));
      }
    });
    _known
      ..clear()
      ..addAll(books.map((b) => b.book.id));
  });

  @override
  Future<void> sync(Ledger? before, Ledger after) => _enqueue(() async {
    final bookId = after.book.id;
    final full = before == null || before.book.id != bookId || !_known.contains(bookId);
    await db.transaction(() async {
      if (full || !identical(before.book, after.book)) await _writeBook(after.book);
      // Daftar kecil (kantong, kategori, anggaran, target, utang): tulis ulang
      // seluruhnya kalau berubah. Transaksi (bisa ribuan): hanya selisihnya.
      if (full || !identical(before.wallets, after.wallets)) await _writeWallets(bookId, after.wallets);
      if (full || !identical(before.categories, after.categories)) await _writeCategories(bookId, after.categories);
      if (full || !identical(before.budgets, after.budgets)) await _writeBudgets(bookId, after.budgets);
      if (full || !identical(before.goals, after.goals)) await _writeGoals(bookId, after.goals);
      if (full || !identical(before.debts, after.debts)) await _writeDebts(bookId, after.debts);
      if (full) {
        await (db.delete(db.txns)..where((t) => t.bookId.equals(bookId))).go();
        await db.batch((b) => b.insertAll(db.txns, [for (final t in after.txns) _txnRow(bookId, t)]));
      } else if (!identical(before.txns, after.txns)) {
        await _diffTxns(bookId, before.txns, after.txns);
      }
    });
    _known.add(bookId);
  });

  Future<void> _writeBook(Book b) => db
      .into(db.books)
      .insertOnConflictUpdate(BooksCompanion.insert(id: b.id, name: b.name, mode: b.mode.name, ownerName: b.ownerName));

  Future<void> _writeWallets(String bookId, List<Wallet> list) async {
    await (db.delete(db.wallets)..where((t) => t.bookId.equals(bookId))).go();
    await db.batch(
      (b) => b.insertAll(db.wallets, [
        for (final (i, w) in list.indexed)
          WalletsCompanion.insert(
            bookId: bookId,
            id: w.id,
            name: w.name,
            type: w.type.name,
            iconKey: w.iconKey,
            color: w.color,
            initialBalance: w.initialBalance,
            sortOrder: Value(i),
          ),
      ]),
    );
  }

  Future<void> _writeCategories(String bookId, List<Category> list) async {
    await (db.delete(db.categories)..where((t) => t.bookId.equals(bookId))).go();
    await db.batch(
      (b) => b.insertAll(db.categories, [
        for (final (i, c) in list.indexed)
          CategoriesCompanion.insert(
            bookId: bookId,
            id: c.id,
            name: c.name,
            type: c.type.name,
            iconKey: c.iconKey,
            color: c.color,
            costGroup: Value(c.group?.name),
            sortOrder: Value(i),
          ),
      ]),
    );
  }

  Future<void> _writeBudgets(String bookId, List<Budget> list) async {
    await (db.delete(db.budgets)..where((t) => t.bookId.equals(bookId))).go();
    await db.batch(
      (b) => b.insertAll(db.budgets, [
        for (final x in list)
          BudgetsCompanion.insert(bookId: bookId, id: x.id, categoryId: x.categoryId, limitAmount: x.limit),
      ]),
    );
  }

  Future<void> _writeGoals(String bookId, List<SavingGoal> list) async {
    await (db.delete(db.goals)..where((t) => t.bookId.equals(bookId))).go();
    await db.batch(
      (b) => b.insertAll(db.goals, [
        for (final g in list)
          GoalsCompanion.insert(
            bookId: bookId,
            id: g.id,
            name: g.name,
            iconKey: g.iconKey,
            target: g.target,
            saved: g.saved,
            deadline: Value(g.deadline),
          ),
      ]),
    );
  }

  Future<void> _writeDebts(String bookId, List<Debt> list) async {
    await (db.delete(db.debts)..where((t) => t.bookId.equals(bookId))).go();
    await db.batch(
      (b) => b.insertAll(db.debts, [
        for (final d in list)
          DebtsCompanion.insert(
            bookId: bookId,
            id: d.id,
            person: d.person,
            amount: d.amount,
            owedToMe: d.owedToMe,
            dueDate: Value(d.dueDate),
            paid: Value(d.paid),
          ),
      ]),
    );
  }

  TxnsCompanion _txnRow(String bookId, Txn t) => TxnsCompanion.insert(
    bookId: bookId,
    id: t.id,
    type: t.type.name,
    amount: t.amount,
    walletId: t.walletId,
    toWalletId: Value(t.toWalletId),
    categoryId: Value(t.categoryId),
    date: t.date,
    note: Value(t.note),
    updatedAt: Value(DateTime.now()),
  );

  /// Hanya menulis transaksi yang baru/berubah dan menghapus yang hilang.
  /// Objek model immutable, jadi "berubah" cukup dicek dengan `identical`.
  Future<void> _diffTxns(String bookId, List<Txn> before, List<Txn> after) async {
    final old = {for (final t in before) t.id: t};
    final changed = [
      for (final t in after)
        if (!identical(old[t.id], t)) t,
    ];
    final afterIds = {for (final t in after) t.id};
    final removed = [
      for (final t in before)
        if (!afterIds.contains(t.id)) t.id,
    ];
    if (changed.isNotEmpty) {
      await db.batch((b) => b.insertAllOnConflictUpdate(db.txns, [for (final t in changed) _txnRow(bookId, t)]));
    }
    if (removed.isNotEmpty) {
      await (db.delete(db.txns)..where((t) => t.bookId.equals(bookId) & t.id.isIn(removed))).go();
    }
  }
}
