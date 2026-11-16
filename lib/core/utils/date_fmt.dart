/// Format tanggal bahasa Indonesia tanpa perlu inisialisasi locale (N03).
library;

const List<String> kMonthShort = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

const List<String> kMonthLong = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// Indeks 0 = Senin (sesuai DateTime.weekday 1).
const List<String> kWeekdayLong = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

const List<String> kWeekdayShort = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

/// Hanya tanggal (jam dibuang).
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// "16 Nov 2026"
String formatDate(DateTime d) => '${d.day} ${kMonthShort[d.month - 1]} ${d.year}';

/// "November 2026"
String formatMonthYear(DateTime d) => '${kMonthLong[d.month - 1]} ${d.year}';

/// "14.05"
String formatTime(DateTime d) => '${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';

/// Label grup riwayat: "Hari ini", "Kemarin", atau "Senin, 16 Nov 2026".
String formatDayHeader(DateTime d, DateTime today) {
  final day = dateOnly(d);
  final t = dateOnly(today);
  if (day == t) return 'Hari ini';
  if (day == t.subtract(const Duration(days: 1))) return 'Kemarin';
  return '${kWeekdayLong[d.weekday - 1]}, ${formatDate(d)}';
}

/// Jumlah hari dalam bulan tertentu.
int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Sapaan sesuai jam.
String greeting(DateTime now) {
  final h = now.hour;
  if (h < 11) return 'Selamat pagi';
  if (h < 15) return 'Selamat siang';
  if (h < 18) return 'Selamat sore';
  return 'Selamat malam';
}
