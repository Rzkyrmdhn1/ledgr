// Alat uji (bukan bagian aplikasi): memastikan database drift benar-benar
// tersimpan di browser.
//
// Cara pakai:
//   flutter build web -t tool/web_db_probe.dart -o /tmp/probe
//   (sajikan foldernya, buka 2x di Chrome dengan profil yang sama)
// Setiap kali dibuka, angka "run" di console naik 1 kalau data tersimpan.
import 'package:drift/drift.dart';
import 'package:flutter/widgets.dart';
import 'package:ledgr/data/local/database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = LedgrDatabase.open();
  final row = await (db.select(db.settings)..where((t) => t.key.equals('probe_run'))).getSingleOrNull();
  final run = int.parse(row?.value ?? '0') + 1;
  await db.into(db.settings).insertOnConflictUpdate(SettingsCompanion.insert(key: 'probe_run', value: '$run'));
  // ignore: avoid_print
  print('[probe] run=$run');
  runApp(Center(child: Text('run=$run', textDirection: TextDirection.ltr)));
}
