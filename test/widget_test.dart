import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Smoke test: aplikasi bisa dibuka dan berhenti di onboarding saat pertama kali.
void main() {
  testWidgets('aplikasi terbuka: splash lalu onboarding', (tester) async {
    await pumpLedgr(tester, onboarded: false);
    expect(find.text('Catat dalam hitungan detik'), findsOneWidget);
    expect(find.byKey(const Key('onboarding_skip')), findsOneWidget);
  });
}
