import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'core/config/supabase_config.dart';
import 'data/local/database.dart';
import 'data/local/ledger_store.dart';
import 'data/remote/auth_service.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Aplikasi keuangan dipakai tegak (requirement M08).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Status bar transparan supaya latar menyatu sampai atas layar.
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));

  // Buka database lokal dan baca semua data sebelum layar pertama tampil.
  final (store, boot) = await openStore();
  // Akun (opsional). Tidak butuh internet saat dimulai; sesi lama dipulihkan.
  final auth = await startAuth();

  runApp(
    ProviderScope(
      overrides: [
        ledgerStoreProvider.overrideWithValue(store),
        bootDataProvider.overrideWithValue(boot),
        authServiceProvider.overrideWithValue(auth),
      ],
      child: const LedgrApp(),
    ),
  );
}

/// Memulai Supabase. Kalau gagal, fitur akun dimatikan dan aplikasi tetap
/// jalan dalam mode tamu.
Future<AuthService> startAuth() async {
  try {
    await Supabase.initialize(url: kSupabaseUrl, publishableKey: kSupabasePublishableKey);
    return SupabaseAuthService(Supabase.instance.client);
  } catch (e) {
    if (kDebugMode) debugPrint('[Ledgr] Supabase gagal dimulai, fitur akun dimatikan: $e');
    return const UnavailableAuthService();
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
