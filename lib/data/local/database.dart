import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// Database lokal Ledgr (SQLite lewat package drift).
///
/// - Android: file `ledgr.sqlite` di folder data aplikasi.
/// - Web/Chrome: SQLite versi WebAssembly (`web/sqlite3.wasm` +
///   `web/drift_worker.js`), disimpan di OPFS atau IndexedDB browser.
///
/// Semua tabel data punya kolom `book_id` dan primary key `(book_id, id)`,
/// karena data contoh buku Pribadi dan Usaha bisa memakai id yang sama.
/// Nominal disimpan sebagai INTEGER Rupiah (tanpa desimal).
/// Kode pendukung (`database.g.dart`) dibuat oleh `dart run build_runner build`.

@DataClassName('BookRow')
class Books extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get mode => text()(); // personal | business
  TextColumn get ownerName => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('WalletRow')
class Wallets extends Table {
  TextColumn get bookId => text().references(Books, #id, onDelete: KeyAction.cascade)();
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => text()(); // cash | bank | ewallet | other
  TextColumn get iconKey => text()();
  IntColumn get color => integer()();
  IntColumn get initialBalance => integer()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {bookId, id};
}

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get bookId => text().references(Books, #id, onDelete: KeyAction.cascade)();
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get type => text()(); // income | expense
  TextColumn get iconKey => text()();
  IntColumn get color => integer()();
  TextColumn get costGroup => text().nullable()(); // cogs | operating (mode Usaha)
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {bookId, id};
}

@DataClassName('TxnRow')
class Txns extends Table {
  TextColumn get bookId => text().references(Books, #id, onDelete: KeyAction.cascade)();
  TextColumn get id => text()();
  TextColumn get type => text()(); // income | expense | transfer
  IntColumn get amount => integer()();
  TextColumn get walletId => text()();
  TextColumn get toWalletId => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {bookId, id};
}

@DataClassName('BudgetRow')
class Budgets extends Table {
  TextColumn get bookId => text().references(Books, #id, onDelete: KeyAction.cascade)();
  TextColumn get id => text()();
  TextColumn get categoryId => text()();
  IntColumn get limitAmount => integer()();

  @override
  Set<Column> get primaryKey => {bookId, id};
}

@DataClassName('GoalRow')
class Goals extends Table {
  TextColumn get bookId => text().references(Books, #id, onDelete: KeyAction.cascade)();
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get iconKey => text()();
  IntColumn get target => integer()();
  IntColumn get saved => integer()();
  DateTimeColumn get deadline => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {bookId, id};
}

@DataClassName('DebtRow')
class Debts extends Table {
  TextColumn get bookId => text().references(Books, #id, onDelete: KeyAction.cascade)();
  TextColumn get id => text()();
  TextColumn get person => text()();
  IntColumn get amount => integer()();
  BoolColumn get owedToMe => boolean()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  BoolColumn get paid => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {bookId, id};
}

/// Pengaturan aplikasi dalam bentuk kunci-nilai (tema, palet, buku aktif, ...).
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Books, Wallets, Categories, Txns, Budgets, Goals, Debts, Settings])
class LedgrDatabase extends _$LedgrDatabase {
  LedgrDatabase(super.e);

  /// Membuka database asli di perangkat (Android) atau browser (web).
  factory LedgrDatabase.open() => LedgrDatabase(
    driftDatabase(
      name: 'ledgr',
      web: DriftWebOptions(sqlite3Wasm: Uri.parse('sqlite3.wasm'), driftWorker: Uri.parse('drift_worker.js')),
    ),
  );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (details) async {
      // Aktifkan foreign key supaya hapus buku ikut menghapus isinya.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
