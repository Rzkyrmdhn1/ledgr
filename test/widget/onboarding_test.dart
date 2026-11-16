import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

void main() {
  testWidgets('onboarding 3 layar lalu setup mode pribadi dengan data contoh', (tester) async {
    await pumpLedgr(tester, onboarded: false);
    expect(find.text('Lanjut'), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding_next')));
    await tester.pumpAndSettle();
    expect(find.text('Lihat uangmu lari ke mana'), findsOneWidget);
    await tester.tap(find.byKey(const Key('onboarding_next')));
    await tester.pumpAndSettle();
    expect(find.text('Mulai sekarang'), findsOneWidget, reason: 'tombol berubah di layar terakhir');
    await tester.tap(find.byKey(const Key('onboarding_next')));
    await tester.pumpAndSettle();

    // Setup: nama kosong harus ditolak.
    expect(find.text('Kenalan dulu, yuk'), findsOneWidget);
    await tester.tap(find.byKey(const Key('setup_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Nama panggilan wajib diisi'), findsOneWidget);

    // Nama terlalu panjang (31 karakter) juga ditolak.
    await tester.enterText(find.byKey(const Key('setup_name')), 'A' * 31);
    await tester.tap(find.byKey(const Key('setup_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Nama panggilan maksimal 30 karakter'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('setup_name')), 'Rizki');
    await tester.tap(find.byKey(const Key('setup_submit')));
    await tester.pumpAndSettle();

    expect(find.text('Rizki 👋'), findsOneWidget);
    expect(find.text('Keuanganku · Pribadi'), findsOneWidget);
    expect(find.byKey(const Key('insight_card')), findsOneWidget);
  });

  testWidgets('lewati onboarding, setup usaha mulai kosong -> empty state', (tester) async {
    await pumpLedgr(tester, onboarded: false);
    await tester.tap(find.byKey(const Key('onboarding_skip')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mode_business')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('setup_name')), 'Rina');
    await tester.tap(find.byKey(const Key('setup_sample'))); // matikan data contoh
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('setup_wallet')), findsOneWidget);
    expect(find.text('Kas toko'), findsOneWidget, reason: 'nama kantong bawaan ikut mode usaha');
    await tester.enterText(find.byKey(const Key('setup_balance')), '150000');
    await tester.pump();
    expect(find.text('150.000'), findsOneWidget, reason: 'saldo awal diformat otomatis');

    await tester.ensureVisible(find.byKey(const Key('setup_submit')));
    await tester.tap(find.byKey(const Key('setup_submit')));
    await tester.pumpAndSettle();

    expect(find.text('Usahaku · Usaha'), findsOneWidget);
    expect(find.text('Rp150.000'), findsWidgets);
    await tester.scrollUntilVisible(find.byKey(const Key('home_empty')), 300, scrollable: scrollableOf('home_list'));
    expect(find.text('Belum ada catatan'), findsOneWidget);
  });

  testWidgets('saldo awal melebihi batas ditolak', (tester) async {
    await pumpLedgr(tester, onboarded: false);
    await tester.tap(find.byKey(const Key('onboarding_skip')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('setup_name')), 'Rizki');
    await tester.tap(find.byKey(const Key('setup_sample')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('setup_balance')), '99999999999'); // 11 digit
    await tester.ensureVisible(find.byKey(const Key('setup_submit')));
    await tester.tap(find.byKey(const Key('setup_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Saldo awal maksimal Rp9.999.999.999'), findsOneWidget);
  });
}
