import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Aplikasi keuangan dipakai tegak (requirement M08).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Status bar transparan supaya latar menyatu sampai atas layar.
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  runApp(const ProviderScope(child: LedgrApp()));
}
