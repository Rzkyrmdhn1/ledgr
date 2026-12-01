import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/core/theme/palettes.dart';
import 'package:ledgr/core/utils/currency.dart';
import 'package:ledgr/state/providers.dart';

import '../helpers.dart';

void main() {
  testWidgets('sembunyikan nominal (F38)', (tester) async {
    await pumpLedgr(tester);
    expect(find.text(kHiddenAmount), findsNothing);
    await tester.tap(find.byKey(const Key('toggle_hide')));
    await tester.pumpAndSettle();
    expect(find.text(kHiddenAmount), findsWidgets);
    expect(find.textContaining('Rp1'), findsNothing);
    await tester.tap(find.byKey(const Key('toggle_hide')));
    await tester.pumpAndSettle();
    expect(find.text(kHiddenAmount), findsNothing);
  });

  testWidgets('mode gelap dan ganti palet di profil (F34)', (tester) async {
    final c = await pumpLedgr(tester);
    await tester.tap(find.byKey(const Key('nav_3')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Gelap'));
    await tester.pumpAndSettle();
    expect(c.read(settingsProvider).themeMode, ThemeMode.dark);
    var theme = Theme.of(tester.element(find.text('Profil').first));
    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.primary, kTealNight.primary);

    // Tema warna dibuka di lembar bawah.
    await tester.ensureVisible(find.byKey(const Key('palette_picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('palette_picker')));
    await tester.pumpAndSettle();
    expect(find.text('Pilih tema warna'), findsOneWidget);
    for (final p in kPalettes.take(4)) {
      expect(find.byKey(Key('palette_${p.id}')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('palette_neon_pop')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 40)); // tutup lembar bawah
    await tester.pumpAndSettle();
    theme = Theme.of(tester.element(find.text('Profil').first));
    expect(theme.colorScheme.primary, kNeonPop.primary);

    await tester.ensureVisible(find.text('Terang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terang'));
    await tester.pumpAndSettle();
    theme = Theme.of(tester.element(find.text('Profil').first));
    expect(theme.brightness, Brightness.light);
    expect(theme.colorScheme.primary, kNeonPop.primaryOnLight);
  });

  testWidgets('pindah ke buku usaha -> laba rugi tampil (F48, F49)', (tester) async {
    await pumpLedgr(tester);
    await tester.tap(find.byKey(const Key('nav_3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('switch_book')));
    await tester.pumpAndSettle();
    expect(find.text('Pindah ke buku Usaha'), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav_0')));
    await tester.pumpAndSettle();
    expect(find.text('Kedai Kopi · Usaha'), findsOneWidget);
    expect(find.byKey(const Key('profit_card')), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav_2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profit_loss')), findsOneWidget);
    expect(find.text('Laba kotor'), findsOneWidget);
  });

  testWidgets('statistik: grafik donat, arus kas, ganti periode', (tester) async {
    await pumpLedgr(tester);
    await tester.tap(find.byKey(const Key('nav_2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('donut_chart')), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);

    await tester.tap(find.text('Minggu'));
    await tester.pumpAndSettle();
    expect(find.text('7 hari terakhir'), findsOneWidget);
    await tester.tap(find.text('Tahun'));
    await tester.pumpAndSettle();
    expect(find.text('Tahun 2026'), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const Key('flow_chart')), 300);
    expect(find.byKey(const Key('flow_chart')), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Kalender boros'), 300);
    expect(find.text('Kalender boros'), findsOneWidget);
  });

  testWidgets('tombol Back Android (M03)', (tester) async {
    await pumpLedgr(tester);
    await tester.tap(find.byKey(const Key('nav_1')));
    await tester.pumpAndSettle();
    expect(find.text('Riwayat'), findsWidgets);

    // Back di tab Riwayat -> kembali ke Beranda.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home_owner')), findsOneWidget);

    // Back di Beranda -> peringatan keluar.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Tekan sekali lagi untuk keluar'), findsOneWidget);
  });

  testWidgets('halaman kelola: anggaran, kantong, kategori, tabungan, utang', (tester) async {
    await pumpLedgr(tester);
    await tester.tap(find.byKey(const Key('nav_3')));
    await tester.pumpAndSettle();

    Future<void> openMenu(String label) async {
      await tester.scrollUntilVisible(find.text(label), 150, scrollable: scrollableOf('profile_list'));
      await tester.scrollUntilVisible(find.text(label), 150, scrollable: scrollableOf('profile_list'));
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await openMenu('Anggaran');
    expect(find.text('Terpakai dari total anggaran'), findsOneWidget);
    expect(find.byKey(const Key('budget_c_jajan')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openMenu('Kantong');
    expect(find.text('Total kekayaan'), findsOneWidget);
    expect(find.byKey(const Key('wallet_card_w_bank')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openMenu('Kategori');
    expect(find.text('Pengeluaran'), findsOneWidget);
    expect(find.text('Makan'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openMenu('Target tabungan');
    expect(find.text('Laptop baru'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openMenu('Utang & piutang');
    expect(find.text('Budi'), findsOneWidget);
    await tester.tap(find.byKey(const Key('debt_toggle_d_2')));
    await tester.pumpAndSettle();
    expect(find.text('Lunas'), findsOneWidget);
  });

  // Minggu 3: keempat menu yang dulu berlabel Soon sekarang fitur asli.
  // (Menggantikan test minggu 1 "fitur yang belum tersedia berlabel Soon".)
  testWidgets('menu Akun & data tidak lagi berlabel Soon dan membuka fiturnya', (tester) async {
    await pumpLedgr(tester);
    await tester.tap(find.byKey(const Key('nav_3')));
    await tester.pumpAndSettle();
    // Gulir sampai paling bawah supaya menu tidak tertutup bottom navigation.
    await tester.drag(find.byKey(const Key('profile_list')), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.text('Soon'), findsNothing);
    expect(find.textContaining('Minggu'), findsNothing);
    expect(find.text('Mati'), findsNWidgets(2), reason: 'status kunci PIN dan pengingat');

    await tester.tap(find.byKey(const Key('menu_reminder')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reminder_switch')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('menu_lock')));
    await tester.pumpAndSettle();
    expect(find.text('Kunci aplikasi mati'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('menu_pdf')));
    await tester.pumpAndSettle();
    expect(find.text('Ekspor laporan PDF'), findsWidgets);
    expect(find.byKey(const Key('export_go')), findsOneWidget);
  });
}
