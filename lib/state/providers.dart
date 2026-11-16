import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/palettes.dart';
import '../data/dummy_data.dart';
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
    state = state.copyWith(txns: _sorted([txn, ...state.txns]));
    return txn.id;
  }

  void updateTxn(Txn updated) {
    state = state.copyWith(txns: _sorted([for (final t in state.txns) t.id == updated.id ? updated : t]));
  }

  /// Menghapus transaksi dan mengembalikannya (untuk tombol Urungkan, F02).
  Txn? deleteTxn(String id) {
    final removed = state.txnById(id);
    if (removed == null) return null;
    state = state.copyWith(txns: state.txns.where((t) => t.id != id).toList());
    return removed;
  }

  void restoreTxn(Txn txn) => state = state.copyWith(txns: _sorted([txn, ...state.txns]));

  void toggleDebtPaid(String id) {
    state = state.copyWith(debts: [for (final d in state.debts) d.id == id ? d.copyWith(paid: !d.paid) : d]);
  }

  static List<Txn> _sorted(List<Txn> list) => list..sort((a, b) => b.date.compareTo(a.date));
}

final ledgerProvider = NotifierProvider<LedgerNotifier, Ledger>(LedgerNotifier.new);
