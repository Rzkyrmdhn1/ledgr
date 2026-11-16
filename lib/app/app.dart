import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/palettes.dart';
import '../state/providers.dart';
import 'router.dart';

/// Akar aplikasi: tema (palet + terang/gelap) dan router.
class LedgrApp extends ConsumerWidget {
  const LedgrApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final palette = paletteById(settings.paletteId);
    return MaterialApp.router(
      title: 'Ledgr',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(palette, Brightness.light),
      darkTheme: buildTheme(palette, Brightness.dark),
      themeMode: settings.themeMode,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
