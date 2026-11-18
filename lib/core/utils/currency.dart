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

/// Skala sumbu grafik dengan angka "cantik" (masukan uji coba #7).
///
/// Langkah dipilih dari deret 1-2-5 × 10ⁿ (misal 100 rb, 200 rb, 500 rb, 1 jt),
/// yang terkecil sehingga jumlah garis di atas nol paling banyak [maxTicks].
/// Contoh: maks 862.500 → langkah 200 rb, puncak 1 jt (0, 200 rb, ..., 1 jt).
/// Hasil: (puncak, langkah), dengan puncak ≥ [maxValue] dan kelipatan langkah.
(int top, int step) niceAxis(int maxValue, {int maxTicks = 5}) {
  if (maxValue <= 0) return (4000, 1000);
  for (var magnitude = 1000; ; magnitude *= 10) {
    for (final m in const [1, 2, 5]) {
      final step = m * magnitude;
      final top = ((maxValue + step - 1) ~/ step) * step;
      if (top ~/ step <= maxTicks) return (top, step);
    }
  }
}

/// Label sumbu tanpa koma (permintaan user): 0, 500, 300 rb, 2 jt, 1.500 rb, 3 M.
/// Nilai yang tidak bulat dalam jt/M ditulis dalam rb supaya tetap tanpa koma.
String formatAxis(int value) {
  if (value >= 1000000000 && value % 1000000000 == 0) return '${value ~/ 1000000000} M';
  if (value >= 1000000 && value % 1000000 == 0) return '${value ~/ 1000000} jt';
  if (value >= 1000 && value % 1000 == 0) return '${groupDigits(value ~/ 1000)} rb';
  return groupDigits(value);
}

/// Teks pengganti saat nominal disembunyikan (fitur F38).
const String kHiddenAmount = 'Rp••••••';
