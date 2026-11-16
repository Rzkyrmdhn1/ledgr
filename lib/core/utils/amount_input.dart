import 'currency.dart';

/// Logika keypad nominal (fitur F04), dipisah dari UI supaya mudah diuji.
///
/// Setiap fungsi menerima nilai sekarang lalu mengembalikan nilai baru.
/// Kalau hasilnya melebihi [kMaxAmount], nilai lama dikembalikan (input diabaikan).
class AmountInput {
  const AmountInput._();

  /// Menambah satu digit di kanan: 12 + 5 -> 125.
  static int appendDigit(int current, int digit) {
    assert(digit >= 0 && digit <= 9);
    final next = current * 10 + digit;
    return next > kMaxAmount ? current : next;
  }

  /// Tombol "000": 25 -> 25000. Diabaikan kalau nilai masih 0.
  static int appendTripleZero(int current) {
    if (current == 0) return 0;
    final next = current * 1000;
    return next > kMaxAmount ? current : next;
  }

  /// Hapus satu digit terakhir: 125 -> 12.
  static int backspace(int current) => current ~/ 10;

  /// Apakah digit berikutnya masih bisa ditambahkan.
  static bool canAppend(int current) => current * 10 <= kMaxAmount;
}
