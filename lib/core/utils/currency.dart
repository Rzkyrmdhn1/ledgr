/// Utilitas format uang Rupiah.
///
/// Semua nominal di Ledgr disimpan sebagai `int` (satuan Rupiah penuh),
/// bukan `double`, supaya tidak ada galat pembulatan (requirement N01).
library;

/// Batas nominal satu transaksi: Rp9.999.999.999 (10 digit).
const int kMaxAmount = 9999999999;

/// Mengelompokkan digit dengan titik: 1250000 -> "1.250.000".
String groupDigits(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    // Sisipkan titik setiap 3 digit dari kanan.
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Format lengkap: 1250000 -> "Rp1.250.000", -25000 -> "-Rp25.000".
String formatRupiah(int value, {bool withSign = false}) {
  final sign = value < 0 ? '-' : (withSign && value > 0 ? '+' : '');
  return '${sign}Rp${groupDigits(value)}';
}

/// Format ringkas untuk sumbu grafik dan kartu kecil:
/// 15000 -> "15 rb", 1250000 -> "1,25 jt", 2000000000 -> "2 M".
String formatCompact(int value) {
  final abs = value.abs();
  final sign = value < 0 ? '-' : '';
  String trim(double v) {
    // Maksimal 2 angka di belakang koma, buang nol yang tidak perlu.
    var s = v.toStringAsFixed(2);
    s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return s.replaceAll('.', ',');
  }

  if (abs >= 1000000000) return '$sign${trim(abs / 1000000000)} M';
  if (abs >= 1000000) return '$sign${trim(abs / 1000000)} jt';
  if (abs >= 1000) return '$sign${trim(abs / 1000)} rb';
  return '$sign$abs';
}

/// Teks pengganti saat nominal disembunyikan (fitur F38).
const String kHiddenAmount = 'Rp••••••';
