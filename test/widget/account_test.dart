import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/app/router.dart';
import 'package:ledgr/data/remote/auth_service.dart';
import 'package:ledgr/state/providers.dart';

import '../helpers.dart';

/// Halaman Akun dengan layanan akun palsu (tanpa server).
/// Uji ke Supabase asli dilakukan terpisah (lihat CATATAN.md minggu 2).
void main() {
  Future<(ProviderContainer, FakeAuthService)> openAccount(WidgetTester tester) async {
    final fake = FakeAuthService();
    final c = await pumpLedgr(tester, overrides: [authServiceProvider.overrideWithValue(fake)]);
    c.read(routerProvider).push(Routes.account);
    await tester.pumpAndSettle();
    return (c, fake);
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('auth_submit')));
    await tester.tap(find.byKey(const Key('auth_submit')));
    await tester.pumpAndSettle();
  }

  testWidgets('validasi: email salah format dan kata sandi baru kurang dari 8 karakter', (tester) async {
    await openAccount(tester);
    await submit(tester);
    expect(find.text('Email wajib diisi'), findsOneWidget);
    expect(find.text('Kata sandi wajib diisi'), findsOneWidget);

    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth_email')), 'rizki@');
    await tester.enterText(find.byKey(const Key('auth_password')), '1234567');
    await submit(tester);
    expect(find.text('Format email tidak valid'), findsOneWidget);
    expect(find.text('Kata sandi minimal 8 karakter'), findsOneWidget);
  });

  testWidgets('daftar: kata sandi tepat 8 karakter diterima', (tester) async {
    final (c, _) = await openAccount(tester);
    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth_email')), 'batas@ledgr.test');
    await tester.enterText(find.byKey(const Key('auth_password')), '12345678');
    await submit(tester);
    expect(c.read(authProvider)?.email, 'batas@ledgr.test');
  });

  testWidgets('masuk: akun lama dengan sandi 6 karakter tetap bisa login', (tester) async {
    final (c, fake) = await openAccount(tester);
    await fake.signUp(email: 'lama@ledgr.test', password: '123456');
    await fake.signOut();
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth_email')), 'lama@ledgr.test');
    await tester.enterText(find.byKey(const Key('auth_password')), '123456');
    await submit(tester);
    expect(c.read(authProvider)?.email, 'lama@ledgr.test');
  });

  testWidgets('daftar -> masuk otomatis -> keluar -> masuk lagi; profil ikut berubah', (tester) async {
    final (c, _) = await openAccount(tester);
    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth_email')), 'teman@ledgr.test');
    await tester.enterText(find.byKey(const Key('auth_password')), 'rahasia123');
    await submit(tester);

    expect(find.byKey(const Key('account_email')), findsOneWidget);
    expect(find.text('teman@ledgr.test'), findsOneWidget);
    expect(c.read(authProvider)?.email, 'teman@ledgr.test');
    expect(c.read(authProvider)?.nickname, 'Rizki', reason: 'nama panggilan diisi dari nama pemilik buku');

    // Minggu 3: keluar membuka pilihan data (tetap di HP / hapus dari HP).
    await tester.tap(find.byKey(const Key('sign_out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign_out_keep')));
    await tester.pumpAndSettle();
    expect(c.read(authProvider), isNull);
    expect(find.byKey(const Key('auth_submit')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('auth_email')), 'teman@ledgr.test');
    await tester.enterText(find.byKey(const Key('auth_password')), 'rahasia123');
    await submit(tester);
    expect(c.read(authProvider)?.email, 'teman@ledgr.test');

    // Kembali ke profil: status akun tampil.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav_3')));
    await tester.pumpAndSettle();
    expect(find.text('Masuk sebagai teman@ledgr.test'), findsOneWidget);
  });

  testWidgets('kata sandi salah dan email sudah terdaftar menampilkan pesan Indonesia', (tester) async {
    final (_, fake) = await openAccount(tester);
    await fake.signUp(email: 'ada@ledgr.test', password: 'benar123');
    await fake.signOut();
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('auth_email')), 'ada@ledgr.test');
    await tester.enterText(find.byKey(const Key('auth_password')), 'salah123');
    await submit(tester);
    expect(find.text('Email atau kata sandi salah.'), findsOneWidget);

    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth_email')), 'ada@ledgr.test');
    await tester.enterText(find.byKey(const Key('auth_password')), 'benar123');
    await submit(tester);
    expect(find.text('Email ini sudah terdaftar. Silakan masuk.'), findsOneWidget);
  });

  testWidgets('tanpa server (Supabase gagal dimulai) tetap aman: pesan jelas, mode tamu', (tester) async {
    // Default authServiceProvider = UnavailableAuthService.
    final c = await pumpLedgr(tester);
    // Jangan di-await: Future dari push baru selesai saat halaman ditutup.
    c.read(routerProvider).push(Routes.account);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('auth_email')), 'a@b.co');
    await tester.enterText(find.byKey(const Key('auth_password')), '123456');
    await submit(tester);
    expect(find.textContaining('Fitur akun belum tersedia'), findsOneWidget);
  });

  test('pesan galat Supabase diterjemahkan', () {
    expect(SupabaseAuthService.messageFor('over_request_rate_limit', '429'), contains('Terlalu banyak percobaan'));
    expect(SupabaseAuthService.messageFor('weak_password', '422'), contains('minimal 8'));
    expect(SupabaseAuthService.messageFor(null, '500'), 'Layanan akun sedang bermasalah. Coba lagi nanti (kode 500).');
    expect(SupabaseAuthService.messageFor('kode_baru', null), 'Layanan akun sedang bermasalah. Coba lagi nanti.');
  });
}
