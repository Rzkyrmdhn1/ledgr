import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/app/router.dart';
import 'package:ledgr/data/dummy_data.dart';
import 'package:ledgr/data/local/ledger_store.dart';
import 'package:ledgr/data/models.dart';
import 'package:ledgr/data/remote/auth_service.dart';
import 'package:ledgr/data/remote/cloud_backup.dart';
import 'package:ledgr/features/lock/lock_service.dart';
import 'package:ledgr/features/report/export_sheet.dart';
import 'package:ledgr/services/notifications.dart';
import 'package:ledgr/state/providers.dart';
import 'package:ledgr/state/reminders.dart';
import 'package:ledgr/state/sync.dart';

import '../helpers.dart';

/// Widget test fitur minggu 3: kunci PIN & sidik jari, ekspor PDF,
/// akun + backup cloud (kepemilikan data, temuan audit T2), dan notifikasi.
/// Semua layanan perangkat/server memakai versi palsu (tanpa HP dan internet).
void main() {
  Future<void> typePin(WidgetTester tester, String pin) async {
    for (final d in pin.split('')) {
      await tester.tap(find.byKey(Key('pin_$d')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  // -------------------------------------------------------------------------
  group('kunci aplikasi (F27, M02)', () {
    testWidgets('pasang PIN: PIN lemah ditolak, ulangan beda ditolak, lalu berhasil', (tester) async {
      final secure = MemorySecureStore();
      final c = await pumpLedgr(tester, overrides: [secureStoreProvider.overrideWithValue(secure)]);
      c.read(routerProvider).push(Routes.security);
      await tester.pumpAndSettle();
      expect(find.text('Kunci aplikasi mati'), findsOneWidget);

      await tester.tap(find.byKey(const Key('lock_switch')));
      await tester.pumpAndSettle();
      expect(find.text('Buat PIN baru'), findsOneWidget);

      await typePin(tester, '111111');
      expect(find.text('PIN terlalu mudah (angka sama semua)'), findsOneWidget);
      await typePin(tester, '123456');
      expect(find.text('PIN terlalu mudah (angka berurutan)'), findsOneWidget);

      await typePin(tester, '258014');
      expect(find.text('Ulangi PIN'), findsOneWidget);
      await typePin(tester, '258015');
      expect(find.text('PIN tidak sama. Ulangi dari awal.'), findsOneWidget);
      expect(find.text('Buat PIN baru'), findsOneWidget);

      await typePin(tester, '258014');
      await typePin(tester, '258014');
      expect(find.text('Ledgr terkunci dengan PIN'), findsOneWidget);
      expect(c.read(lockProvider).enabled, isTrue);
      expect(c.read(lockProvider).locked, isFalse, reason: 'baru pasang PIN tidak langsung terkunci');
      // Yang tersimpan hanya hash + salt, bukan PIN asli (N05).
      expect(secure.values.keys, containsAll([LockKeys.pinHash, LockKeys.pinSalt]));
      expect(secure.values.values.any((v) => v.contains('258014')), isFalse);
    });

    testWidgets('kunci otomatis setelah ditinggal; PIN salah, sisa percobaan, lalu PIN benar', (tester) async {
      final c = await pumpLedgr(tester);
      await c.read(lockProvider.notifier).setPin('258014');
      await tester.pumpAndSettle();

      // Jeda bawaan 30 detik: 29 detik belum terkunci (batas), 30 detik terkunci.
      c.read(lockProvider.notifier).onResumed(const Duration(seconds: 29));
      await tester.pump();
      expect(find.byKey(const Key('lock_screen')), findsNothing);
      c.read(lockProvider.notifier).onResumed(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('lock_screen')), findsOneWidget);
      expect(find.text('Ledgr terkunci'), findsOneWidget);

      await typePin(tester, '000000');
      expect(find.text('PIN salah. Sisa 4 percobaan.'), findsOneWidget);
      await typePin(tester, '258014');
      expect(find.byKey(const Key('lock_screen')), findsNothing);
      expect(find.byKey(const Key('toggle_hide')), findsOneWidget, reason: 'kembali ke beranda');
    });

    testWidgets('5 kali salah: PIN diblokir 30 detik (tombol tidak merespons)', (tester) async {
      final c = await pumpLedgr(tester);
      await c.read(lockProvider.notifier).setPin('258014');
      c.read(lockProvider.notifier).lockNow();
      await tester.pumpAndSettle();
      for (var i = 0; i < 5; i++) {
        await typePin(tester, '999999');
      }
      expect(find.textContaining('Terlalu banyak salah'), findsOneWidget);
      // PIN benar pun ditolak selama diblokir (jam test tidak maju).
      await typePin(tester, '258014');
      expect(c.read(lockProvider).locked, isTrue);
    });

    testWidgets('sidik jari aktif: aplikasi terbuka otomatis saat dibuka', (tester) async {
      final salt = newSalt();
      final bio = FakeBiometricAuth();
      final c = await pumpLedgr(
        tester,
        overrides: [
          lockBootProvider.overrideWithValue(LockBoot(pinHash: hashPin('258014', salt), salt: salt, biometric: true)),
          biometricProvider.overrideWithValue(bio),
        ],
      );
      expect(bio.calls, 1);
      expect(c.read(lockProvider).locked, isFalse);
      expect(find.byKey(const Key('lock_screen')), findsNothing);
    });

    testWidgets('sidik jari gagal: tetap terkunci dan diminta PIN', (tester) async {
      final salt = newSalt();
      final c = await pumpLedgr(
        tester,
        overrides: [
          lockBootProvider.overrideWithValue(LockBoot(pinHash: hashPin('258014', salt), salt: salt, biometric: true)),
          biometricProvider.overrideWithValue(FakeBiometricAuth(succeed: false)),
        ],
      );
      expect(c.read(lockProvider).locked, isTrue);
      expect(find.text('Sidik jari tidak dikenali. Pakai PIN.'), findsOneWidget);
      expect(find.byKey(const Key('pin_bio')), findsOneWidget);
      await typePin(tester, '258014');
      expect(c.read(lockProvider).locked, isFalse);
    });

    testWidgets('lupa PIN: data & PIN di HP dihapus, kembali ke onboarding', (tester) async {
      final salt = newSalt();
      final store = MemoryLedgerStore(StoredData(books: [DummyData.personal(today: kToday)]));
      final c = await pumpLedgr(
        tester,
        overrides: [
          ledgerStoreProvider.overrideWithValue(store),
          lockBootProvider.overrideWithValue(LockBoot(pinHash: hashPin('258014', salt), salt: salt)),
        ],
      );
      await tester.tap(find.byKey(const Key('lock_forgot')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lock_forgot_cancel')));
      await tester.pumpAndSettle();
      expect(find.text('Masukkan PIN 6 digit'), findsOneWidget, reason: 'Batal kembali ke PIN');

      await tester.tap(find.byKey(const Key('lock_forgot')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lock_wipe')));
      await tester.pumpAndSettle();
      expect(c.read(lockProvider).enabled, isFalse);
      expect(store.books, isEmpty);
      expect(c.read(settingsProvider).onboarded, isFalse);
      expect(find.byKey(const Key('onboarding_next')), findsOneWidget);
    });

    testWidgets('mematikan kunci wajib PIN lama; jeda kunci bisa diganti', (tester) async {
      final c = await pumpLedgr(tester);
      await c.read(lockProvider.notifier).setPin('258014');
      c.read(routerProvider).push(Routes.security);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('delay_0')));
      await tester.pumpAndSettle();
      expect(c.read(lockProvider).delaySeconds, 0);
      c.read(lockProvider.notifier).onResumed(Duration.zero);
      expect(c.read(lockProvider).locked, isTrue, reason: 'pilihan "Langsung"');
      await tester.pumpAndSettle();
      await typePin(tester, '258014');

      await tester.tap(find.byKey(const Key('lock_switch')));
      await tester.pumpAndSettle();
      await typePin(tester, '123123');
      expect(find.text('PIN salah. Sisa 4 percobaan.'), findsOneWidget);
      await typePin(tester, '258014');
      expect(c.read(lockProvider).enabled, isFalse);
      expect(find.text('Kunci aplikasi dimatikan'), findsOneWidget);
    });
  });

  test('blokir PIN berakhir setelah 30 detik (jam maju)', () {
    var now = kToday;
    final c = ProviderContainer(overrides: [clockProvider.overrideWithValue(() => now)]);
    addTearDown(c.dispose);
    final n = c.read(lockProvider.notifier);
    return n.setPin('258014').then((_) {
      for (var i = 0; i < 4; i++) {
        expect(n.check('000000'), PinResult.wrong);
      }
      expect(n.check('000000'), PinResult.lockedOut);
      expect(n.check('258014'), PinResult.lockedOut);
      now = now.add(const Duration(seconds: 29));
      expect(n.check('258014'), PinResult.lockedOut, reason: 'belum 30 detik');
      now = now.add(const Duration(seconds: 1));
      expect(n.check('258014'), PinResult.ok);
    });
  });

  // -------------------------------------------------------------------------
  group('ekspor laporan PDF (F25)', () {
    testWidgets('dari Statistik: pilih Bulan lalu lalu bagikan file PDF asli', (tester) async {
      Uint8List? shared;
      String? name;
      await pumpLedgr(
        tester,
        overrides: [
          pdfSharerProvider.overrideWithValue((bytes, fileName) async {
            shared = bytes;
            name = fileName;
          }),
        ],
      );
      await tester.tap(find.byKey(const Key('nav_2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_pdf')));
      await tester.pumpAndSettle();
      expect(find.text('Periode: November 2026'), findsOneWidget);
      await tester.tap(find.byKey(const Key('period_lastMonth')));
      await tester.pumpAndSettle();
      expect(find.text('Periode: Oktober 2026'), findsOneWidget);

      await tester.tap(find.byKey(const Key('export_go')));
      // Membaca font dari aset dan menyusun PDF adalah pekerjaan async sungguhan.
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
      await tester.pumpAndSettle();

      expect(name, 'Ledgr_Keuanganku_Oktober_2026.pdf');
      expect(String.fromCharCodes(shared!.take(5)), '%PDF-');
      expect(find.text('Laporan Oktober 2026 siap dibagikan'), findsOneWidget);
    });

    testWidgets('gagal membagikan: pesan galat, lembar tetap terbuka', (tester) async {
      await pumpLedgr(
        tester,
        overrides: [pdfSharerProvider.overrideWithValue((_, _) async => throw Exception('dibatalkan'))],
      );
      await tester.tap(find.byKey(const Key('nav_2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_pdf')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_go')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
      await tester.pumpAndSettle();
      expect(find.text('Gagal membuat PDF. Coba lagi.'), findsOneWidget);
      expect(find.byKey(const Key('export_go')), findsOneWidget);
    });
  });

  // -------------------------------------------------------------------------
  group('akun + backup cloud (F28, F29, audit T2)', () {
    late FakeAuthService auth;
    late MemoryCloudBackup cloud;

    setUp(() {
      auth = FakeAuthService();
      cloud = MemoryCloudBackup(userId: () => auth.currentUser?.id);
    });

    Future<ProviderContainer> open(WidgetTester tester, {StoredData? boot, MemoryLedgerStore? store}) async {
      final c = await pumpLedgr(
        tester,
        overrides: [
          authServiceProvider.overrideWithValue(auth),
          cloudBackupProvider.overrideWithValue(cloud),
          if (boot != null) bootDataProvider.overrideWithValue(boot),
          if (store != null) ledgerStoreProvider.overrideWithValue(store),
        ],
      );
      c.read(routerProvider).push(Routes.account);
      await tester.pumpAndSettle();
      return c;
    }

    Future<void> signIn(WidgetTester tester, String email, {bool register = false}) async {
      if (register) {
        await tester.tap(find.text('Daftar'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byKey(const Key('auth_email')), email);
      await tester.enterText(find.byKey(const Key('auth_password')), 'rahasia123');
      await tester.ensureVisible(find.byKey(const Key('auth_submit')));
      await tester.tap(find.byKey(const Key('auth_submit')));
      await tester.pumpAndSettle();
    }

    StoredData saved(Ledger l, {String? owner}) =>
        StoredData(books: [l], settings: {SettingKeys.onboarded: 'true', SettingKeys.ownerUserId: ?owner});

    testWidgets('tamu daftar akun baru: data HP jadi milik akun, di-backup, lalu backup otomatis', (tester) async {
      final c = await open(tester, boot: saved(DummyData.personal(today: kToday)));
      await signIn(tester, 'baru@ledgr.test', register: true);

      expect(c.read(syncProvider).ownerUserId, 'u_1');
      expect(cloud.uploads, 1);
      expect(cloud.hasData('u_1'), isTrue);
      expect(find.byKey(const Key('backup_card')), findsOneWidget);
      expect(find.text('Semua data sudah di-backup'), findsOneWidget);

      // Perubahan baru -> menunggu backup -> otomatis terkirim setelah jeda.
      c
          .read(ledgerProvider.notifier)
          .addTxn(type: TxnType.income, amount: 5000, walletId: 'w_1', categoryId: 'c_gaji', date: kToday);
      await tester.pump();
      expect(c.read(syncProvider).pending, isTrue);
      expect(find.text('Ada perubahan yang belum di-backup'), findsOneWidget);
      await tester.pump(SyncNotifier.debounce + const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(cloud.uploads, 2);
      expect(c.read(syncProvider).pending, isFalse);

      // "HP lain": data cloud sama dengan data HP ini.
      final restored = await cloud.download();
      expect(restored.single.txns.length, c.read(ledgerProvider).txns.length);
    });

    testWidgets('akun sudah punya backup: pilih "Pakai data cloud" mengganti data HP', (tester) async {
      await auth.signUp(email: 'lama@ledgr.test', password: 'rahasia123');
      await cloud.upload('u_1', [DummyData.business(today: kToday)]);
      await auth.signOut();

      final c = await open(tester, boot: saved(DummyData.personal(today: kToday)));
      await signIn(tester, 'lama@ledgr.test');
      expect(find.byKey(const Key('dlg_guest_cloud')), findsOneWidget);
      await tester.tap(find.byKey(const Key('dlg_yes')));
      await tester.pumpAndSettle();

      expect(c.read(ledgerProvider).book.mode, BookMode.business);
      expect(c.read(syncProvider).ownerUserId, 'u_1');
      expect(find.textContaining('Data dipulihkan: 1 buku'), findsOneWidget);
    });

    testWidgets('akun sudah punya backup: pilih "Pakai data HP ini" mengganti backup cloud', (tester) async {
      await auth.signUp(email: 'lama@ledgr.test', password: 'rahasia123');
      await cloud.upload('u_1', [DummyData.business(today: kToday)]);
      await auth.signOut();

      final c = await open(tester, boot: saved(DummyData.personal(today: kToday)));
      await signIn(tester, 'lama@ledgr.test');
      await tester.tap(find.byKey(const Key('dlg_no')));
      await tester.pumpAndSettle();
      expect(c.read(ledgerProvider).book.mode, BookMode.personal);
      expect((await cloud.download()).single.book.mode, BookMode.personal);
    });

    testWidgets('data HP milik akun lain: tidak diunggah; "Ganti data" mengosongkan HP', (tester) async {
      final store = MemoryLedgerStore();
      final c = await open(
        tester,
        boot: saved(DummyData.personal(today: kToday), owner: 'u_lain'),
        store: store,
      );
      await signIn(tester, 'b@ledgr.test', register: true);
      expect(find.byKey(const Key('dlg_other_owner')), findsOneWidget);
      expect(cloud.uploads, 0, reason: 'data akun lain tidak boleh terunggah ke akun ini');

      await tester.tap(find.byKey(const Key('dlg_yes')));
      await tester.pumpAndSettle();
      expect(c.read(syncProvider).ownerUserId, 'u_1');
      expect(store.books, isEmpty);
      expect(find.byKey(const Key('onboarding_next')), findsOneWidget, reason: 'akun baru mulai dari setup');
    });

    testWidgets('data HP milik akun lain: "Batal & keluar" tidak mengubah apa pun', (tester) async {
      final c = await open(
        tester,
        boot: saved(DummyData.personal(today: kToday), owner: 'u_lain'),
      );
      await signIn(tester, 'b@ledgr.test', register: true);
      await tester.tap(find.byKey(const Key('dlg_no')));
      await tester.pumpAndSettle();
      expect(c.read(authProvider), isNull);
      expect(c.read(syncProvider).ownerUserId, 'u_lain');
      expect(cloud.uploads, 0);
    });

    testWidgets('offline saat masuk: data belum dihubungkan, bisa dicoba lagi', (tester) async {
      cloud.failWith = const BackupFailure('Tidak ada koneksi internet. Nanti dicoba lagi.', offline: true);
      final c = await open(tester, boot: saved(DummyData.personal(today: kToday)));
      await signIn(tester, 'c@ledgr.test', register: true);
      expect(find.byKey(const Key('link_card')), findsOneWidget);
      expect(find.text('Tidak ada koneksi internet. Nanti dicoba lagi.'), findsOneWidget);
      expect(c.read(syncProvider).ownerUserId, isNull, reason: 'tanpa cek cloud, data tidak diklaim');

      cloud.failWith = null;
      await tester.tap(find.byKey(const Key('link_retry')));
      await tester.pumpAndSettle();
      expect(c.read(syncProvider).ownerUserId, 'u_1');
      expect(find.byKey(const Key('backup_card')), findsOneWidget);
    });

    testWidgets('backup manual gagal karena offline: status offline, perubahan tetap menunggu', (tester) async {
      final c = await open(tester, boot: saved(DummyData.personal(today: kToday)));
      await signIn(tester, 'd@ledgr.test', register: true);
      c.read(syncProvider.notifier).setAutoBackup(false);
      c.read(ledgerProvider.notifier).deleteTxn(c.read(ledgerProvider).txns.first.id);
      cloud.failWith = const BackupFailure('Tidak ada koneksi internet. Nanti dicoba lagi.', offline: true);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('backup_now')));
      await tester.pumpAndSettle();
      expect(c.read(syncProvider).status, SyncStatus.offline);
      expect(c.read(syncProvider).pending, isTrue);
      expect(find.text('Tidak ada koneksi internet. Nanti dicoba lagi.'), findsWidgets);

      cloud.failWith = null;
      await tester.tap(find.byKey(const Key('backup_now')));
      await tester.pumpAndSettle();
      expect(c.read(syncProvider).pending, isFalse);
      expect(find.textContaining('Backup selesai'), findsOneWidget);
    });

    testWidgets('pulihkan dari cloud mengembalikan transaksi yang terhapus di HP', (tester) async {
      final c = await open(tester, boot: saved(DummyData.personal(today: kToday)));
      await signIn(tester, 'e@ledgr.test', register: true);
      final before = c.read(ledgerProvider).txns.length;
      c.read(syncProvider.notifier).setAutoBackup(false);
      c.read(ledgerProvider.notifier).deleteTxn(c.read(ledgerProvider).txns.first.id);
      await tester.pumpAndSettle();
      expect(c.read(ledgerProvider).txns.length, before - 1);

      await tester.tap(find.byKey(const Key('restore')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dlg_restore')), findsOneWidget);
      await tester.tap(find.byKey(const Key('dlg_yes')));
      await tester.pumpAndSettle();
      expect(c.read(ledgerProvider).txns.length, before);
    });

    testWidgets('keluar & hapus data HP: data lokal hilang, backup cloud tetap ada', (tester) async {
      final store = MemoryLedgerStore();
      final c = await open(
        tester,
        boot: saved(DummyData.personal(today: kToday)),
        store: store,
      );
      await signIn(tester, 'f@ledgr.test', register: true);
      await tester.tap(find.byKey(const Key('sign_out')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dlg_sign_out')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sign_out_wipe')));
      await tester.pumpAndSettle();

      expect(c.read(authProvider), isNull);
      expect(c.read(syncProvider).ownerUserId, isNull);
      expect(store.books, isEmpty);
      expect(cloud.hasData('u_1'), isTrue);
      expect(find.byKey(const Key('onboarding_next')), findsOneWidget);
    });
  });

  // -------------------------------------------------------------------------
  group('notifikasi (F17, F39)', () {
    testWidgets('pengingat harian: aktif terjadwal 20.00; izin ditolak = tetap mati + pesan', (tester) async {
      final notifs = FakeLocalNotifs(permission: false);
      final c = await pumpLedgr(tester, overrides: [localNotifsProvider.overrideWithValue(notifs)]);
      await tester.tap(find.byKey(const Key('home_notif')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('reminder_switch')));
      await tester.pumpAndSettle();
      expect(c.read(reminderProvider).enabled, isFalse);
      expect(find.textContaining('Izin notifikasi ditolak'), findsOneWidget);

      notifs.permission = true;
      await tester.tap(find.byKey(const Key('reminder_switch')));
      await tester.pumpAndSettle();
      expect(c.read(reminderProvider).enabled, isTrue);
      expect(notifs.scheduled, (20, 0));

      await c.read(reminderProvider.notifier).setTime(7, 5);
      expect(notifs.scheduled, (7, 5), reason: 'ganti jam = jadwal ulang');
      await tester.pumpAndSettle();
      expect(find.text('07.05'), findsOneWidget);

      await tester.tap(find.byKey(const Key('reminder_switch')));
      await tester.pumpAndSettle();
      expect(notifs.scheduled, isNull);
    });

    testWidgets('peringatan anggaran muncul saat anggaran terlampaui', (tester) async {
      final notifs = FakeLocalNotifs();
      final c = await pumpLedgr(tester, overrides: [localNotifsProvider.overrideWithValue(notifs)]);
      c.read(ledgerProvider.notifier).setBudget(categoryId: 'c_makan', limit: 1000);
      await tester.pumpAndSettle();
      expect(notifs.shown.single.$2, 'Anggaran Makan terlampaui');

      // Mematikan peringatan: perubahan berikutnya tidak memunculkan notifikasi.
      await c.read(reminderProvider.notifier).setBudgetAlerts(false);
      c.read(ledgerProvider.notifier).setBudget(categoryId: 'c_transport', limit: 1000);
      await tester.pumpAndSettle();
      expect(notifs.shown.length, 1);
    });

    testWidgets('di browser: notifikasi tidak didukung, pesan jelas', (tester) async {
      await pumpLedgr(tester);
      await tester.tap(find.byKey(const Key('home_notif')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notif_unsupported')), findsOneWidget);
      await tester.tap(find.byKey(const Key('reminder_switch')));
      await tester.pumpAndSettle();
      expect(find.text('Notifikasi hanya tersedia di aplikasi Android.'), findsOneWidget);
    });
  });

  // -------------------------------------------------------------------------
  testWidgets('layar HP kecil (360x640): semua layar baru tampil tanpa terpotong', (tester) async {
    final auth = FakeAuthService();
    final cloud = MemoryCloudBackup(userId: () => auth.currentUser?.id);
    final c = await pumpLedgr(
      tester,
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        cloudBackupProvider.overrideWithValue(cloud),
        localNotifsProvider.overrideWithValue(FakeLocalNotifs()),
        biometricProvider.overrideWithValue(FakeBiometricAuth(succeed: false)),
      ],
    );
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    await tester.pumpAndSettle();

    for (final route in [Routes.security, Routes.reminders, Routes.account]) {
      c.read(routerProvider).push(route);
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    // Akun yang sudah masuk + kartu backup.
    await auth.signUp(email: 'kecil@ledgr.test', password: 'rahasia123');
    c.read(routerProvider).push(Routes.account);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('backup_card')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Lembar ekspor PDF.
    await tester.tap(find.byKey(const Key('nav_2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export_pdf')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('export_go')), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const Key('export_go')))).pop();
    await tester.pumpAndSettle();

    // Layar kunci + panel lupa PIN (sidik jari aktif tapi gagal).
    await c.read(lockProvider.notifier).setPin('258014');
    await tester.pumpAndSettle();
    c.read(lockProvider.notifier).lockNow();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lock_screen')), findsOneWidget);
    await tester.tap(find.byKey(const Key('lock_forgot')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lock_wipe')), findsOneWidget);
  });
}
