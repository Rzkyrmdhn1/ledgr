import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/core/utils/amount_input.dart';
import 'package:ledgr/core/utils/currency.dart';
import 'package:ledgr/core/utils/date_fmt.dart';

void main() {
  group('formatRupiah', () {
    test('nominal normal', () {
      expect(formatRupiah(0), 'Rp0');
      expect(formatRupiah(500), 'Rp500');
      expect(formatRupiah(25000), 'Rp25.000');
      expect(formatRupiah(1250000), 'Rp1.250.000');
    });
    test('negatif dan tanda plus', () {
      expect(formatRupiah(-25000), '-Rp25.000');
      expect(formatRupiah(15000, withSign: true), '+Rp15.000');
      expect(formatRupiah(0, withSign: true), 'Rp0');
    });
    test('batas maksimal', () {
      expect(formatRupiah(kMaxAmount), 'Rp9.999.999.999');
    });
  });

  group('formatCompact', () {
    test('ribuan, jutaan, miliaran', () {
      expect(formatCompact(950), '950');
      expect(formatCompact(15000), '15 rb');
      expect(formatCompact(1250000), '1,25 jt');
      expect(formatCompact(2000000), '2 jt');
      expect(formatCompact(3500000000), '3,5 M');
      expect(formatCompact(-15000), '-15 rb');
    });
  });

  group('AmountInput (keypad F04)', () {
    test('mengetik digit berurutan', () {
      var v = 0;
      for (final d in [2, 5, 0, 0, 0]) {
        v = AmountInput.appendDigit(v, d);
      }
      expect(v, 25000);
    });
    test('nol di depan diabaikan', () {
      expect(AmountInput.appendDigit(0, 0), 0);
    });
    test('tombol 000', () {
      expect(AmountInput.appendTripleZero(25), 25000);
      expect(AmountInput.appendTripleZero(0), 0, reason: '000 saat kosong tidak berpengaruh');
    });
    test('hapus satu digit', () {
      expect(AmountInput.backspace(12345), 1234);
      expect(AmountInput.backspace(7), 0);
      expect(AmountInput.backspace(0), 0);
    });
    test('melebihi batas diabaikan', () {
      expect(AmountInput.appendDigit(kMaxAmount, 9), kMaxAmount);
      expect(AmountInput.appendTripleZero(99999999), 99999999);
      expect(AmountInput.canAppend(999999999), isTrue);
      expect(AmountInput.canAppend(kMaxAmount), isFalse);
    });
  });

  group('format tanggal Indonesia', () {
    final today = DateTime(2026, 11, 16, 20);
    test('tanggal dan bulan', () {
      expect(formatDate(DateTime(2026, 11, 16)), '16 Nov 2026');
      expect(formatMonthYear(DateTime(2026, 8, 1)), 'Agustus 2026');
      expect(formatTime(DateTime(2026, 1, 1, 7, 5)), '07.05');
    });
    test('header hari', () {
      expect(formatDayHeader(DateTime(2026, 11, 16, 9), today), 'Hari ini');
      expect(formatDayHeader(DateTime(2026, 11, 15, 23), today), 'Kemarin');
      expect(formatDayHeader(DateTime(2026, 11, 13), today), 'Jumat, 13 Nov 2026');
    });
    test('jumlah hari per bulan termasuk kabisat', () {
      expect(daysInMonth(2026, 2), 28);
      expect(daysInMonth(2028, 2), 29);
      expect(daysInMonth(2026, 11), 30);
    });
    test('sapaan', () {
      expect(greeting(DateTime(2026, 1, 1, 7)), 'Selamat pagi');
      expect(greeting(DateTime(2026, 1, 1, 13)), 'Selamat siang');
      expect(greeting(DateTime(2026, 1, 1, 16)), 'Selamat sore');
      expect(greeting(DateTime(2026, 1, 1, 20)), 'Selamat malam');
    });
  });
}
