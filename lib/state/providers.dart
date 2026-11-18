import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/palettes.dart';
import '../core/utils/currency.dart';
import '../data/dummy_data.dart';
import '../data/finance_calc.dart';
import '../data/models.dart';

/// Sumber waktu. Di-override di test supaya tanggal "hari ini" tetap.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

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
}

/// Minggu 1: pengaturan hanya di memori. Minggu 2 disimpan ke perangkat.
class SettingsNotifier extends Notifier<SettingsState> {
  @override
  SettingsState build() => const SettingsState();

  void setThemeMode(ThemeMode mode) => state = state.copyWith(themeMode: mode);
  void setPalette(String id) => state = state.copyWith(paletteId: paletteById(id).id);
  void toggleHideAmounts() => state = state.copyWith(hideAmounts: !state.hideAmounts);
  void completeOnboarding() => state = state.copyWith(onboarded: true);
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

/// Menyimpan buku yang sedang aktif. Minggu 1 seluruhnya di memori (data contoh);
/// minggu 2 diganti repository drift + Supabase dengan antarmuka yang sama.
class LedgerNotifier extends Notifier<Ledger> {
  var _idCounter = 0;

  DateTime get _now => ref.read(clockProvider)();

  @override
  Ledger build() => DummyData.personal(today: _now);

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

  /// Pindah ke buku contoh mode lain (demo fitur dua buku).
  void switchMode(BookMode mode) {
    final owner = state.book.ownerName;
    state = mode == BookMode.business
        ? DummyData.business(today: _now, ownerName: owner)
        : DummyData.personal(today: _now, ownerName: owner);
  }

  String _newId(String prefix) => '${prefix}_new_${++_idCounter}';

  /// Menerapkan [next] sebagai state baru kalau tidak ada kantong yang jadi minus.
  void _commit(Ledger next) {
    final short = FinanceCalc.shortfall(state, next);
    if (short != null) throw InsufficientBalanceException(short);
    state = next;
  }

  /// Memeriksa tanpa menyimpan: apakah [next] membuat saldo minus? (untuk UI)
  BalanceShortfall? check(Ledger next) => FinanceCalc.shortfall(state, next);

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

  void toggleDebtPaid(String id) {
    state = state.copyWith(debts: [for (final d in state.debts) d.id == id ? d.copyWith(paid: !d.paid) : d]);
  }

  static List<Txn> _sorted(List<Txn> list) => list..sort((a, b) => b.date.compareTo(a.date));
}

final ledgerProvider = NotifierProvider<LedgerNotifier, Ledger>(LedgerNotifier.new);
