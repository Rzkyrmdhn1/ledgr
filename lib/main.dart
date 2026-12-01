import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config/supabase_config.dart';
import 'data/local/database.dart';
import 'data/local/ledger_store.dart';
import 'data/remote/auth_service.dart';
import 'data/remote/cloud_backup.dart';
import 'features/lock/lock_service.dart';
import 'services/notifications.dart';
import 'state/providers.dart';
import 'state/reminders.dart';
import 'state/sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Aplikasi keuangan dipakai tegak (requirement M08).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Status bar transparan supaya latar menyatu sampai atas layar.
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));

  // Buka database lokal dan baca semua data sebelum layar pertama tampil.
  final (store, boot) = await openStore();
  // Akun (opsional). Tidak butuh internet saat dimulai; sesi lama dipulihkan.
  final (auth, cloud) = await startAuth();
  // Notifikasi lokal (Android) dan kunci aplikasi (PIN di penyimpanan aman).
  final notifs = await startNotifications();
  const secure = DeviceSecureStore();
  final lockBoot = await LockBoot.load(secure);

  runApp(
    ProviderScope(
      overrides: [
        ledgerStoreProvider.overrideWithValue(store),
        bootDataProvider.overrideWithValue(boot),
        authServiceProvider.overrideWithValue(auth),
        cloudBackupProvider.overrideWithValue(cloud),
        localNotifsProvider.overrideWithValue(notifs),
        secureStoreProvider.overrideWithValue(secure),
        biometricProvider.overrideWithValue(kIsWeb ? FakeBiometricAuth(available: false) : DeviceBiometricAuth()),
        lockBootProvider.overrideWithValue(lockBoot),
      ],
      child: const LedgrApp(),
    ),
  );
}

/// Memulai Supabase. Kalau gagal, fitur akun & backup dimatikan dan aplikasi
/// tetap jalan dalam mode tamu.
Future<(AuthService, CloudBackup)> startAuth() async {
  try {
    await Supabase.initialize(url: kSupabaseUrl, publishableKey: kSupabasePublishableKey);
    final client = Supabase.instance.client;
    return (SupabaseAuthService(client) as AuthService, SupabaseCloudBackup(client) as CloudBackup);
  } catch (e) {
    if (kDebugMode) debugPrint('[Ledgr] Supabase gagal dimulai, fitur akun dimatikan: $e');
    return (const UnavailableAuthService() as AuthService, const UnavailableCloudBackup() as CloudBackup);
  }
}

/// Notifikasi lokal hanya di Android. Kalau gagal dimulai, fitur notifikasi dimatikan.
Future<LocalNotifs> startNotifications() async {
  if (kIsWeb) return const UnsupportedLocalNotifs();
  try {
    final n = PluginLocalNotifs();
    await n.init();
    return n;
  } catch (e) {
    if (kDebugMode) debugPrint('[Ledgr] notifikasi gagal dimulai: $e');
    return const UnsupportedLocalNotifs();
  }
}

/// Membuka SQLite (drift). Kalau gagal (misal browser memblokir penyimpanan),
/// aplikasi tetap jalan dengan penyimpanan memori dan mencetak penyebabnya.
Future<(LedgerStore, StoredData)> openStore() async {
  try {
    final store = DriftLedgerStore(LedgrDatabase.open());
    final boot = await store.load();
    if (kDebugMode) debugPrint('[Ledgr] database siap: ${boot.books.length} buku, ${boot.settings.length} pengaturan');
    return (store as LedgerStore, boot);
  } catch (e) {
    if (kDebugMode) debugPrint('[Ledgr] database gagal dibuka, memakai memori: $e');
    return (MemoryLedgerStore() as LedgerStore, StoredData.empty);
  }
}
