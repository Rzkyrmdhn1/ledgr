import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'data/local/database.dart';
import 'data/local/ledger_store.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Aplikasi keuangan dipakai tegak (requirement M08).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Status bar transparan supaya latar menyatu sampai atas layar.
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));

  // Buka database lokal dan baca semua data sebelum layar pertama tampil.
  final (store, boot) = await openStore();

  runApp(
    ProviderScope(
      overrides: [ledgerStoreProvider.overrideWithValue(store), bootDataProvider.overrideWithValue(boot)],
      child: const LedgrApp(),
    ),
  );
}

/// Membuka SQLite (drift). Kalau gagal (misal browser memblokir penyimpanan),
/// aplikasi tetap jalan dengan penyimpanan memori dan mencetak penyebabnya.
Future<(LedgerStore, StoredData)> openStore() async {
  try {
    final store = DriftLedgerStore(LedgrDatabase.open());
    final boot = await store.load();
    debugPrint('[Ledgr] database siap: ${boot.books.length} buku, ${boot.settings.length} pengaturan');
    return (store as LedgerStore, boot);
  } catch (e) {
    debugPrint('[Ledgr] database gagal dibuka, memakai memori: $e');
    return (MemoryLedgerStore() as LedgerStore, StoredData.empty);
  }
}
