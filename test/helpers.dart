import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/app/app.dart';
import 'package:ledgr/features/onboarding/splash_page.dart';
import 'package:ledgr/state/providers.dart';

/// "Hari ini" yang tetap untuk semua test: Senin, 16 Nov 2026 pukul 20.00.
final kToday = DateTime(2026, 11, 16, 20);

/// Ukuran layar HP portrait (mirip POCO F7: 1080x2400, dpr 2.75 -> 393x873 dp).
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

/// Menjalankan aplikasi. Kalau [onboarded] true, onboarding dilewati dan
/// aplikasi langsung masuk beranda dengan data contoh pribadi.
Future<ProviderContainer> pumpLedgr(
  WidgetTester tester, {
  bool onboarded = true,
  List<Override> overrides = const [],
}) async {
  usePhoneScreen(tester);
  final container = ProviderContainer(overrides: [clockProvider.overrideWithValue(() => kToday), ...overrides]);
  addTearDown(container.dispose);
  if (onboarded) container.read(settingsProvider.notifier).completeOnboarding();
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const LedgrApp()));
  // Lewati splash.
  await tester.pump(SplashPage.duration + const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
  return container;
}

/// Mengetik nominal lewat keypad di layar tambah transaksi.
Future<void> typeAmount(WidgetTester tester, String keys) async {
  // Contoh: '25k' = 2, 5, 000
  for (final ch in keys.split('')) {
    final label = ch == 'k' ? '000' : ch;
    await tester.tap(find.byKey(Key('key_$label')));
    await tester.pump();
  }
}

/// Scrollable vertikal milik list dengan [key] (halaman bisa punya list horizontal juga).
Finder scrollableOf(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(Scrollable)).first;

/// Container Riverpod tanpa UI (untuk test logika notifier), "hari ini" = [kToday].
class ProviderContainerForTest {
  static ProviderContainer create() {
    final c = ProviderContainer(overrides: [clockProvider.overrideWithValue(() => kToday)]);
    addTearDown(c.dispose);
    return c;
  }
}
