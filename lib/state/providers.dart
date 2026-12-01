import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/palettes.dart';
import '../core/utils/currency.dart';
import '../data/dummy_data.dart';
import '../data/finance_calc.dart';
import '../data/local/ledger_store.dart';
import '../data/models.dart';
import '../data/remote/auth_service.dart';

/// Sumber waktu. Di-override di test supaya tanggal "hari ini" tetap.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// ---------------- Penyimpanan ----------------

/// Lapisan penyimpanan. Di `main.dart` diganti [DriftLedgerStore] (SQLite);
/// default memori supaya test tidak menyentuh database asli.
final ledgerStoreProvider = Provider<LedgerStore>((ref) => MemoryLedgerStore());

/// Data yang dibaca dari penyimpanan saat aplikasi dibuka (di-override di `main.dart`).
final bootDataProvider = Provider<StoredData>((ref) => StoredData.empty);

// ---------------- Pengaturan tampilan ----------------

/// Untuk pratinjau/demo: `--dart-define=LEDGR_SKIP_ONBOARDING=true` langsung
/// masuk beranda dengan data contoh. Default false (alur normal).
const bool kSkipOnboarding = bool.fromEnvironment('LEDGR_SKIP_ONBOARDING');

class SettingsState {
  const SettingsState({
    this.themeMode = ThemeMode.system,
    this.paletteId = 'teal_night',
    this.hideAmounts = false,
    this.onboarded = kSkipOnboarding,
  });

  final ThemeMode themeMode;
  final String paletteId;

  /// Sembunyikan nominal (F38).
  final bool hideAmounts;

  /// Sudah melewati onboarding + setup awal.
  final bool onboarded;

  SettingsState copyWith({ThemeMode? themeMode, String? paletteId, bool? hideAmounts, bool? onboarded}) =>
      SettingsState(
        themeMode: themeMode ?? this.themeMode,
        paletteId: paletteId ?? this.paletteId,
        hideAmounts: hideAmounts ?? this.hideAmounts,
        onboarded: onboarded ?? this.onboarded,
      );

  /// Membaca pengaturan tersimpan; nilai yang tidak ada/rusak memakai default.
  factory SettingsState.fromStored(Map<String, String> s) => SettingsState(
    themeMode: ThemeMode.values.asNameMap()[s[SettingKeys.themeMode]] ?? ThemeMode.system,
    paletteId: paletteById(s[SettingKeys.paletteId] ?? 'teal_night').id,
    hideAmounts: s[SettingKeys.hideAmounts] == 'true',
    onboarded: kSkipOnboarding || s[SettingKeys.onboarded] == 'true',
  );
}

/// Pengaturan tampilan. Setiap perubahan langsung disimpan ke perangkat
/// sehingga tema, palet, dan status onboarding diingat saat aplikasi dibuka lagi.
class SettingsNotifier extends Notifier<SettingsState> {
  @override
  SettingsState build() => SettingsState.fromStored(ref.read(bootDataProvider).settings);

  LedgerStore get _store => ref.read(ledgerStoreProvider);

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
    _store.saveSetting(SettingKeys.themeMode, mode.name);
  }

  void setPalette(String id) {
    state = state.copyWith(paletteId: paletteById(id).id);
    _store.saveSetting(SettingKeys.paletteId, state.paletteId);
  }

  void toggleHideAmounts() {
    state = state.copyWith(hideAmounts: !state.hideAmounts);
    _store.saveSetting(SettingKeys.hideAmounts, '${state.hideAmounts}');
  }

  void completeOnboarding() {
    state = state.copyWith(onboarded: true);
    _store.saveSetting(SettingKeys.onboarded, 'true');
  }

  /// Kembali ke onboarding (setelah data di HP dihapus).
  void resetOnboarding() {
    state = state.copyWith(onboarded: false);
    _store.saveSetting(SettingKeys.onboarded, 'false');
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(SettingsNotifier.new);

// ---------------- Data buku (ledger) ----------------

/// Dilempar saat sebuah perubahan akan membuat saldo kantong minus
/// (masukan uji coba #6: transfer/pengeluaran melebihi saldo harus diblokir).
class InsufficientBalanceException implements Exception {
  const InsufficientBalanceException(this.shortfall);
  final BalanceShortfall shortfall;

  /// Pesan untuk pengguna, misal "Saldo Tunai tidak cukup. Saldo sekarang Rp472.000."
  String get message =>
      'Saldo ${shortfall.wallet.name} tidak cukup. Saldo sekarang ${formatRupiah(shortfall.available)}.';

  @override
  String toString() => message;
}

/// Dilempar saat data tidak boleh dihapus/diubah (misal kantong yang masih dipakai).
class LedgerRuleException implements Exception {
  const LedgerRuleException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Buku yang sedang aktif + semua perubahannya.
///
/// Semua perubahan lewat [_commit], lalu otomatis disimpan ke [LedgerStore]
/// (drift/SQLite) oleh `listenSelf`, jadi data tidak hilang saat aplikasi
/// ditutup. Semua buku dimuat ke memori saat aplikasi dibuka (datanya kecil),
/// sehingga pindah buku tidak perlu menunggu database.
class LedgerNotifier extends Notifier<Ledger> {
  /// Semua buku yang dikenal, diindeks dengan id buku.
  final Map<String, Ledger> _books = {};
  final _rnd = Random();
  var _idCounter = 0;

  /// true selama [replaceAll] mengganti state: perubahan itu sudah ditulis
  /// lewat [LedgerStore.replaceAll], jadi tidak perlu disimpan lagi.
  var _replacing = false;

  DateTime get _now => ref.read(clockProvider)();
  LedgerStore get _store => ref.read(ledgerStoreProvider);

  @override
  Ledger build() {
    final boot = ref.read(bootDataProvider);
    _books
      ..clear()
      ..addEntries(boot.books.map((b) => MapEntry(b.book.id, b)));
    final active = _books[boot.settings[SettingKeys.activeBookId]] ?? _books.values.firstOrNull;

    // Simpan setiap perubahan state ke penyimpanan (dan ingat buku aktif).
    var savedActive = boot.settings[SettingKeys.activeBookId];
    listenSelf((previous, next) {
      // previous == null: state awal dari build() (sudah tersimpan, atau data
      // contoh sementara sebelum setup) -> tidak perlu ditulis.
      if (previous == null) return;
      if (_replacing) {
        savedActive = next.book.id;
        return;
      }
      _books[next.book.id] = next;
      _store.sync(previous.book.id == next.book.id ? previous : null, next);
      if (next.book.id != savedActive) {
        savedActive = next.book.id;
        _store.saveSetting(SettingKeys.activeBookId, next.book.id);
      }
    });

    // Belum ada data tersimpan: tampilkan data contoh (baru disimpan setelah setup).
    return active ?? DummyData.personal(today: _now);
  }

  /// Daftar buku yang tersimpan (untuk fitur pindah buku).
  List<Book> get books => [for (final l in _books.values) l.book];

  /// Isi semua buku (untuk backup ke cloud). Kalau belum ada yang tersimpan
  /// (mode demo `LEDGR_SKIP_ONBOARDING`), buku yang sedang tampil dipakai.
  List<Ledger> get allLedgers => _books.isEmpty ? [state] : _books.values.toList();

  /// Mengganti seluruh data di perangkat, misalnya dengan data dari backup
  /// cloud, atau mengosongkannya ([books] kosong) saat data dihapus dari HP.
  /// Kalau kosong, state kembali ke data contoh (belum disimpan) sampai setup awal.
  Future<void> replaceAll(List<Ledger> books, {String? activeBookId}) async {
    _books
      ..clear()
      ..addEntries(books.map((b) => MapEntry(b.book.id, b)));
    final write = _store.replaceAll(books);
    _replacing = true;
    try {
      state = _books[activeBookId] ?? _books.values.firstOrNull ?? DummyData.personal(today: _now);
    } finally {
      _replacing = false;
    }
    if (_books.isNotEmpty) await _store.saveSetting(SettingKeys.activeBookId, state.book.id);
    await write;
  }

  /// Dipanggil dari layar setup awal (F33 + F48).
  void setupBook({
    required BookMode mode,
    required String ownerName,
    required String bookName,
    required bool withSampleData,
    String walletName = 'Tunai',
    int initialBalance = 0,
  }) {
    if (withSampleData) {
      state = mode == BookMode.business
          ? DummyData.business(today: _now, ownerName: ownerName, bookName: bookName)
          : DummyData.personal(today: _now, ownerName: ownerName, bookName: bookName);
    } else {
      state = DummyData.empty(
        mode: mode,
        ownerName: ownerName,
        bookName: bookName,
        walletName: walletName,
        initialBalance: initialBalance,
      );
    }
  }

  /// Pindah ke buku mode lain. Kalau buku itu sudah pernah dibuat, datanya
  /// dipakai lagi (tidak ditimpa); kalau belum, dibuatkan buku contoh.
  void switchMode(BookMode mode) {
    final existing = _books.values.where((l) => l.book.mode == mode).firstOrNull;
    if (existing != null) {
      state = existing;
      return;
    }
    final owner = state.book.ownerName;
    state = mode == BookMode.business
        ? DummyData.business(today: _now, ownerName: owner)
        : DummyData.personal(today: _now, ownerName: owner);
  }

  /// Id unik yang tetap unik walau aplikasi ditutup-buka (waktu + acak + urutan).
  String _newId(String prefix) =>
      '${prefix}_${_now.microsecondsSinceEpoch.toRadixString(36)}${_rnd.nextInt(1 << 20).toRadixString(36)}${++_idCounter}';

  /// Menerapkan [next] sebagai state baru kalau tidak ada kantong yang jadi minus.
  void _commit(Ledger next) {
    final short = FinanceCalc.shortfall(state, next);
    if (short != null) throw InsufficientBalanceException(short);
    state = next;
  }

  /// Memeriksa tanpa menyimpan: apakah [next] membuat saldo minus? (untuk UI)
  BalanceShortfall? check(Ledger next) => FinanceCalc.shortfall(state, next);

  // ---------------- Transaksi ----------------

  /// Menambah transaksi baru dan mengembalikan id-nya.
  String addTxn({
    required TxnType type,
    required int amount,
    required String walletId,
    required DateTime date,
    String? toWalletId,
    String? categoryId,
    String note = '',
  }) {
    final txn = Txn(
      id: _newId('t'),
      type: type,
      amount: amount,
      walletId: walletId,
      toWalletId: type == TxnType.transfer ? toWalletId : null,
      categoryId: type == TxnType.transfer ? null : categoryId,
      date: date,
      note: note.trim(),
    );
    _commit(state.copyWith(txns: _sorted([txn, ...state.txns])));
    return txn.id;
  }

  /// Buku hasil penggantian satu transaksi (dipakai [updateTxn] dan pemeriksaan di UI).
  Ledger withUpdated(Txn updated) =>
      state.copyWith(txns: _sorted([for (final t in state.txns) t.id == updated.id ? updated : t]));

  /// Buku hasil penghapusan satu transaksi.
  Ledger withoutTxn(String id) => state.copyWith(txns: state.txns.where((t) => t.id != id).toList());

  void updateTxn(Txn updated) => _commit(withUpdated(updated));

  /// Menghapus transaksi dan mengembalikannya (untuk tombol Urungkan, F02).
  /// Ditolak kalau menghapusnya membuat saldo minus (misal menghapus pemasukan
  /// yang uangnya sudah terpakai).
  Txn? deleteTxn(String id) {
    final removed = state.txnById(id);
    if (removed == null) return null;
    _commit(withoutTxn(id));
    return removed;
  }

  void restoreTxn(Txn txn) => _commit(state.copyWith(txns: _sorted([txn, ...state.txns])));

  // ---------------- Kantong (F10) ----------------

  String addWallet({
    required String name,
    required WalletType type,
    required String iconKey,
    required int color,
    int initialBalance = 0,
  }) {
    final w = Wallet(
      id: _newId('w'),
      name: name.trim(),
      type: type,
      iconKey: iconKey,
      color: color,
      initialBalance: initialBalance,
    );
    _commit(state.copyWith(wallets: [...state.wallets, w]));
    return w.id;
  }

  /// Mengubah kantong. Menurunkan saldo awal tetap dicek supaya saldo tidak minus.
  void updateWallet(Wallet w) =>
      _commit(state.copyWith(wallets: [for (final x in state.wallets) x.id == w.id ? w : x]));

  /// Jumlah transaksi yang memakai kantong (asal atau tujuan).
  int walletUsage(String id) => state.txns.where((t) => t.walletId == id || t.toWalletId == id).length;

  /// Menghapus kantong. Ditolak kalau masih dipakai transaksi atau tinggal satu.
  void deleteWallet(String id) {
    if (state.wallets.length <= 1) throw const LedgerRuleException('Minimal harus ada satu kantong.');
    final used = walletUsage(id);
    if (used > 0) {
      throw LedgerRuleException('Kantong masih dipakai $used transaksi. Hapus/pindahkan transaksinya dulu.');
    }
    _commit(state.copyWith(wallets: state.wallets.where((w) => w.id != id).toList()));
  }

  // ---------------- Kategori (F13) ----------------

  String addCategory({
    required String name,
    required TxnType type,
    required String iconKey,
    required int color,
    CostGroup? group,
  }) {
    final c = Category(id: _newId('c'), name: name.trim(), type: type, iconKey: iconKey, color: color, group: group);
    _commit(state.copyWith(categories: [...state.categories, c]));
    return c.id;
  }

  void updateCategory(Category c) =>
      _commit(state.copyWith(categories: [for (final x in state.categories) x.id == c.id ? c : x]));

  int categoryUsage(String id) => state.txns.where((t) => t.categoryId == id).length;

  /// Menghapus kategori (beserta anggarannya). Ditolak kalau masih dipakai transaksi.
  void deleteCategory(String id) {
    final used = categoryUsage(id);
    if (used > 0) throw LedgerRuleException('Kategori masih dipakai $used transaksi.');
    _commit(
      state.copyWith(
        categories: state.categories.where((c) => c.id != id).toList(),
        budgets: state.budgets.where((b) => b.categoryId != id).toList(),
      ),
    );
  }

  // ---------------- Anggaran (F16) ----------------

  /// Menambah atau mengganti anggaran kategori (satu anggaran per kategori).
  void setBudget({required String categoryId, required int limit}) {
    final existing = state.budgets.where((b) => b.categoryId == categoryId).firstOrNull;
    _commit(
      state.copyWith(
        budgets: existing == null
            ? [...state.budgets, Budget(id: _newId('b'), categoryId: categoryId, limit: limit)]
            : [for (final b in state.budgets) b.categoryId == categoryId ? b.copyWith(limit: limit) : b],
      ),
    );
  }

  void deleteBudget(String categoryId) =>
      _commit(state.copyWith(budgets: state.budgets.where((b) => b.categoryId != categoryId).toList()));

  // ---------------- Target tabungan (F18) ----------------

  String addGoal({required String name, required String iconKey, required int target, DateTime? deadline}) {
    final g = SavingGoal(
      id: _newId('g'),
      name: name.trim(),
      iconKey: iconKey,
      target: target,
      saved: 0,
      deadline: deadline,
    );
    _commit(state.copyWith(goals: [...state.goals, g]));
    return g.id;
  }

  void updateGoal(SavingGoal g) => _commit(state.copyWith(goals: [for (final x in state.goals) x.id == g.id ? g : x]));

  /// Menambah (atau mengurangi, kalau negatif) jumlah yang sudah ditabung.
  void addToGoal(String id, int amount) {
    final g = state.goals.firstWhere((x) => x.id == id);
    final saved = g.saved + amount;
    if (saved < 0) throw const LedgerRuleException('Jumlah tabungan tidak boleh kurang dari 0.');
    updateGoal(g.copyWith(saved: saved));
  }

  void deleteGoal(String id) => _commit(state.copyWith(goals: state.goals.where((g) => g.id != id).toList()));

  // ---------------- Utang-piutang (F19) ----------------

  String addDebt({required String person, required int amount, required bool owedToMe, DateTime? dueDate}) {
    final d = Debt(id: _newId('d'), person: person.trim(), amount: amount, owedToMe: owedToMe, dueDate: dueDate);
    _commit(state.copyWith(debts: [...state.debts, d]));
    return d.id;
  }

  void updateDebt(Debt d) => _commit(state.copyWith(debts: [for (final x in state.debts) x.id == d.id ? d : x]));

  void toggleDebtPaid(String id) {
    _commit(state.copyWith(debts: [for (final d in state.debts) d.id == id ? d.copyWith(paid: !d.paid) : d]));
  }

  void deleteDebt(String id) => _commit(state.copyWith(debts: state.debts.where((d) => d.id != id).toList()));

  static List<Txn> _sorted(List<Txn> list) => list..sort((a, b) => b.date.compareTo(a.date));
}

final ledgerProvider = NotifierProvider<LedgerNotifier, Ledger>(LedgerNotifier.new);

// ---------------- Akun (Supabase Auth, opsional) ----------------

/// Layanan akun. Di `main.dart` diganti [SupabaseAuthService]; default
/// "tidak tersedia" supaya test tidak menghubungi server.
final authServiceProvider = Provider<AuthService>((ref) => const UnavailableAuthService());

/// Akun yang sedang masuk, atau null (mode tamu).
class AuthNotifier extends Notifier<AuthUser?> {
  AuthService get _svc => ref.read(authServiceProvider);

  @override
  AuthUser? build() {
    final sub = _svc.changes.listen((u) => state = u);
    ref.onDispose(sub.cancel);
    return _svc.currentUser;
  }

  Future<void> signUp({required String email, required String password, String? nickname}) async =>
      state = await _svc.signUp(email: email, password: password, nickname: nickname);

  Future<void> signIn({required String email, required String password}) async =>
      state = await _svc.signIn(email: email, password: password);

  Future<void> signOut() async {
    await _svc.signOut();
    state = null;
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthUser?>(AuthNotifier.new);
