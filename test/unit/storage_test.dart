import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/data/dummy_data.dart';
import 'package:ledgr/data/finance_calc.dart';
import 'package:ledgr/data/local/database.dart';
import 'package:ledgr/data/local/ledger_store.dart';
import 'package:ledgr/data/models.dart';
import 'package:ledgr/state/providers.dart';

import '../helpers.dart';

/// Test penyimpanan lokal (drift + SQLite asli, file di memori).
///
/// Pola "buka ulang": tulis lewat satu [DriftLedgerStore], lalu baca lewat
/// store baru di database yang sama. Ini meniru aplikasi ditutup lalu dibuka.
void main() {
  late LedgrDatabase db;

  setUp(() => db = LedgrDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  /// Container Riverpod seperti di main.dart, memakai store drift.
  Future<(ProviderContainer, DriftLedgerStore)> openApp() async {
    final store = DriftLedgerStore(db);
    final boot = await store.load();
    final c = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => kToday),
        ledgerStoreProvider.overrideWithValue(store),
        bootDataProvider.overrideWithValue(boot),
      ],
    );
    addTearDown(c.dispose);
    return (c, store);
  }

  test('database kosong: belum ada buku dan pengaturan', () async {
    final data = await DriftLedgerStore(db).load();
    expect(data.books, isEmpty);
    expect(data.settings, isEmpty);
  });

  test('simpan buku contoh lalu baca ulang: isi dan saldo sama persis', () async {
    final original = DummyData.personal(today: kToday);
    final store = DriftLedgerStore(db);
    await store.sync(null, original);
    await store.flush();

    final loaded = (await DriftLedgerStore(db).load()).books.single;
    expect(loaded.book.name, original.book.name);
    expect(loaded.wallets.map((w) => w.id), original.wallets.map((w) => w.id), reason: 'urutan kantong tetap');
    expect(loaded.categories.length, original.categories.length);
    expect(loaded.txns.length, original.txns.length);
    expect(loaded.budgets.length, original.budgets.length);
    expect(loaded.goals.length, original.goals.length);
    expect(loaded.debts.length, original.debts.length);
    for (final w in original.wallets) {
      expect(FinanceCalc.walletBalance(loaded, w.id), FinanceCalc.walletBalance(original, w.id), reason: w.name);
    }
    final t0 = original.txns.first;
    final l0 = loaded.txnById(t0.id)!;
    expect(
      (l0.type, l0.amount, l0.walletId, l0.toWalletId, l0.categoryId, l0.note, l0.date),
      (t0.type, t0.amount, t0.walletId, t0.toWalletId, t0.categoryId, t0.note, t0.date),
    );
  });

  test('catat, edit, hapus transaksi -> tetap ada setelah aplikasi dibuka ulang', () async {
    var (c, store) = await openApp();
    c
        .read(ledgerProvider.notifier)
        .setupBook(mode: BookMode.personal, ownerName: 'Rizki', bookName: 'Keuanganku', withSampleData: true);
    final n = c.read(ledgerProvider.notifier);
    final id = n.addTxn(
      type: TxnType.expense,
      amount: 25000,
      walletId: 'w_cash',
      categoryId: 'c_makan',
      date: kToday,
      note: 'Bakso',
    );
    final first = c.read(ledgerProvider).txns.firstWhere((t) => t.id != id);
    n.updateTxn(first.copyWith(note: 'diedit'));
    final victim = c.read(ledgerProvider).txns.last;
    n.deleteTxn(victim.id);
    final expected = c.read(ledgerProvider);
    await store.flush();

    // "Tutup" dan "buka" lagi.
    (c, store) = await openApp();
    final l = c.read(ledgerProvider);
    expect(l.txns.length, expected.txns.length);
    expect(l.txnById(id)!.note, 'Bakso');
    expect(l.txnById(first.id)!.note, 'diedit');
    expect(l.txnById(victim.id), isNull);
    expect(FinanceCalc.totalBalance(l), FinanceCalc.totalBalance(expected));
  });

  test('pengaturan (tema, palet, sembunyikan nominal, onboarding) diingat', () async {
    var (c, store) = await openApp();
    expect(c.read(settingsProvider).onboarded, isFalse);
    c.read(settingsProvider.notifier)
      ..setThemeMode(ThemeMode.dark)
      ..setPalette('neon_pop')
      ..toggleHideAmounts()
      ..completeOnboarding();
    await store.flush();

    (c, store) = await openApp();
    final s = c.read(settingsProvider);
    expect(s.themeMode, ThemeMode.dark);
    expect(s.paletteId, 'neon_pop');
    expect(s.hideAmounts, isTrue);
    expect(s.onboarded, isTrue);
  });

  test('pengaturan rusak di database memakai nilai default', () {
    final s = SettingsState.fromStored({SettingKeys.themeMode: 'ungu', SettingKeys.paletteId: 'tidak_ada'});
    expect(s.themeMode, ThemeMode.system);
    expect(s.paletteId, 'teal_night');
  });

  test('dua buku: data Pribadi tidak tertimpa saat pindah ke Usaha dan kembali', () async {
    var (c, store) = await openApp();
    final n = c.read(ledgerProvider.notifier);
    n.setupBook(
      mode: BookMode.personal,
      ownerName: 'Rizki',
      bookName: 'Pribadi',
      withSampleData: false,
      initialBalance: 50000,
    );
    final cash = c.read(ledgerProvider).wallets.first.id;
    n.addTxn(
      type: TxnType.income,
      amount: 100000,
      walletId: cash,
      categoryId: c.read(ledgerProvider).categories.firstWhere((x) => x.type == TxnType.income).id,
      date: kToday,
    );
    n.switchMode(BookMode.business);
    expect(c.read(ledgerProvider).book.isBusiness, isTrue);
    n.switchMode(BookMode.personal);
    expect(c.read(ledgerProvider).txns.length, 1, reason: 'buku pribadi yang lama dipakai lagi');
    n.switchMode(BookMode.business); // buku aktif terakhir = Usaha
    await store.flush();

    (c, store) = await openApp();
    expect(c.read(ledgerProvider).book.isBusiness, isTrue, reason: 'buku aktif diingat');
    expect(c.read(ledgerProvider.notifier).books.length, 2);
    c.read(ledgerProvider.notifier).switchMode(BookMode.personal);
    expect(FinanceCalc.totalBalance(c.read(ledgerProvider)), 150000);
  });

  test('kantong, kategori, anggaran, target, utang tersimpan', () async {
    var (c, store) = await openApp();
    final n = c.read(ledgerProvider.notifier);
    n.setupBook(mode: BookMode.personal, ownerName: 'R', bookName: 'B', withSampleData: false);
    final w = n.addWallet(
      name: 'Dana',
      type: WalletType.ewallet,
      iconKey: 'ewallet',
      color: 0xFF4C9AFF,
      initialBalance: 20000,
    );
    final cat = n.addCategory(name: 'Kopi', type: TxnType.expense, iconKey: 'jajan', color: 0xFFF472B6);
    n.setBudget(categoryId: cat, limit: 150000);
    final g = n.addGoal(name: 'Laptop', iconKey: 'laptop', target: 8000000);
    n.addToGoal(g, 250000);
    final d = n.addDebt(person: 'Andi', amount: 50000, owedToMe: true);
    n.toggleDebtPaid(d);
    await store.flush();

    (c, store) = await openApp();
    final l = c.read(ledgerProvider);
    expect(l.walletById(w)!.name, 'Dana');
    expect(FinanceCalc.walletBalance(l, w), 20000);
    expect(l.categoryById(cat)!.name, 'Kopi');
    expect(l.budgets.single.limit, 150000);
    expect(l.goals.single.saved, 250000);
    expect(l.debts.single.paid, isTrue);
  });
}
