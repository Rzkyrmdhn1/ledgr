import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/core/utils/currency.dart';
import 'package:ledgr/data/dummy_data.dart';
import 'package:ledgr/data/finance_calc.dart';
import 'package:ledgr/data/models.dart';

import '../helpers.dart';

/// Test unit untuk masukan #6 (saldo minus) dan #7 (sumbu grafik).
void main() {
  group('niceAxis + formatAxis (#7)', () {
    test('contoh dari screenshot teman: maks 1,29 jt dan 862,5 rb', () {
      expect(niceAxis(862500), (1000000, 200000)); // 0, 200 rb, 400 rb, 600 rb, 800 rb, 1 jt
      expect(niceAxis(1290000), (1500000, 500000)); // 0, 500 rb, 1 jt, 1.500 rb
      expect(niceAxis(300000), (300000, 100000));
    });

    test('batas: 0, angka kecil, dan angka sangat besar', () {
      expect(niceAxis(0), (4000, 1000));
      expect(niceAxis(1), (1000, 1000));
      expect(niceAxis(kMaxAmount), (10000000000, 2000000000));
    });

    test('label tanpa koma', () {
      expect(formatAxis(0), '0');
      expect(formatAxis(200000), '200 rb');
      expect(formatAxis(1000000), '1 jt');
      expect(formatAxis(1500000), '1.500 rb');
      expect(formatAxis(3000000000), '3 M');
    });

    test('properti untuk banyak nilai: puncak >= maks, kelipatan langkah, maks 5 garis, tanpa koma', () {
      for (var v = 1; v < 20000000000; v = (v * 1.37).ceil() + 7) {
        final (top, step) = niceAxis(v);
        expect(top, greaterThanOrEqualTo(v), reason: 'v=$v');
        expect(top % step, 0, reason: 'v=$v');
        expect(top ~/ step, inInclusiveRange(1, 5), reason: 'v=$v');
        for (var y = 0; y <= top; y += step) {
          expect(formatAxis(y).contains(','), isFalse, reason: 'v=$v y=$y');
        }
      }
    });
  });

  group('label tanggal grafik (#7)', () {
    test('mingguan: M1 + "1-7 Nov" sampai "29-30 Nov"', () {
      final weeks = FinanceCalc.weeklyFlowInMonth(const [], DateTime(2026, 11, 16));
      expect(weeks.map((w) => w.label), ['M1', 'M2', 'M3', 'M4', 'M5']);
      expect(weeks.map((w) => w.sublabel), ['1-7 Nov', '8-14 Nov', '15-21 Nov', '22-28 Nov', '29-30 Nov']);
    });

    test('Februari 2026 (28 hari) = 4 minggu, tanpa M5', () {
      final weeks = FinanceCalc.weeklyFlowInMonth(const [], DateTime(2026, 2, 3));
      expect(weeks.length, 4);
      expect(weeks.last.sublabel, '22-28 Feb');
    });

    test('Januari (31 hari): minggu terakhir "29-31 Jan"', () {
      final weeks = FinanceCalc.weeklyFlowInMonth(const [], DateTime(2026, 1, 3));
      expect(weeks.last.sublabel, '29-31 Jan');
    });

    test('harian: nama hari + tanggal, hari terakhir = hari ini', () {
      final days = FinanceCalc.dailyFlow(const [], kToday, 7);
      expect(days.last.label, 'Sen');
      expect(days.last.sublabel, '16');
      expect(days.first.sublabel, '10');
    });
  });

  group('FinanceCalc.shortfall (#6)', () {
    final base = DummyData.personal(today: kToday);
    Ledger plus(Txn t) => base.copyWith(txns: [t, ...base.txns]);
    final cash = FinanceCalc.walletBalance(base, 'w_cash');

    test('transfer lebih besar dari saldo -> kantong asal dilaporkan', () {
      final s = FinanceCalc.shortfall(
        base,
        plus(
          Txn(
            id: 'x',
            type: TxnType.transfer,
            amount: cash + 1,
            walletId: 'w_cash',
            toWalletId: 'w_bank',
            date: kToday,
          ),
        ),
      );
      expect(s, isNotNull);
      expect(s!.wallet.id, 'w_cash');
      expect(s.available, cash);
    });

    test('transfer tepat sebesar saldo -> aman (saldo 0)', () {
      final s = FinanceCalc.shortfall(
        base,
        plus(
          Txn(id: 'x', type: TxnType.transfer, amount: cash, walletId: 'w_cash', toWalletId: 'w_bank', date: kToday),
        ),
      );
      expect(s, isNull);
    });

    test('pemasukan tidak pernah menyebabkan kekurangan', () {
      final s = FinanceCalc.shortfall(
        base,
        plus(Txn(id: 'x', type: TxnType.income, amount: 1, walletId: 'w_cash', categoryId: 'c_gaji', date: kToday)),
      );
      expect(s, isNull);
    });
  });
}
