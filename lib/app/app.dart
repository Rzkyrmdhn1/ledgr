import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/palettes.dart';
import '../features/lock/lock_screen.dart';
import '../state/providers.dart';
import '../state/reminders.dart';
import '../state/sync.dart';
import 'router.dart';

/// Akar aplikasi: tema (palet + terang/gelap), router, dan layar kunci.
class LedgrApp extends ConsumerWidget {
  const LedgrApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final palette = paletteById(settings.paletteId);
    // Pemantau latar belakang yang harus selalu hidup selama aplikasi berjalan:
    // backup otomatis (sync) dan peringatan anggaran (reminder).
    ref.listen(syncProvider, (_, _) {});
    ref.listen(reminderProvider, (_, _) {});
    return MaterialApp.router(
      title: 'Ledgr',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(palette, Brightness.light),
      darkTheme: buildTheme(palette, Brightness.dark),
      themeMode: settings.themeMode,
      routerConfig: ref.watch(routerProvider),
      // Layar kunci PIN di atas semua halaman (F27).
      builder: (context, child) => LockGate(child: child ?? const SizedBox()),
    );
  }
}
