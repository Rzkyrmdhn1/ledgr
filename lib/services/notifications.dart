import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Notifikasi lokal (F17 peringatan anggaran, F39 pengingat harian).
/// Semua notifikasi dibuat di HP sendiri, tanpa server dan gratis.
abstract class LocalNotifs {
  /// false di platform yang tidak mendukung jadwal (misal Chrome).
  bool get supported;

  Future<void> init();

  /// Meminta izin notifikasi (Android 13+). true = diizinkan.
  Future<bool> requestPermission();

  /// Menjadwalkan pengingat setiap hari pada jam:menit lokal.
  Future<void> scheduleDailyReminder(int hour, int minute);
  Future<void> cancelDailyReminder();

  /// Menampilkan notifikasi sekarang (peringatan anggaran).
  Future<void> showBudgetAlert(int id, String title, String body);
}

/// Id notifikasi tetap.
abstract final class NotifIds {
  static const dailyReminder = 1;

  /// Peringatan anggaran: 1000 + kode kategori, supaya satu kategori satu notifikasi.
  static int budget(String categoryId) => 1000 + categoryId.hashCode.abs() % 100000;
}

/// Nama zona waktu dari selisih UTC perangkat. Indonesia: WIB/WITA/WIT.
/// Selain itu memakai zona "Etc/GMT" (tandanya terbalik menurut standar IANA).
String zoneNameForOffset(Duration offset) {
  switch (offset.inMinutes) {
    case 420:
      return 'Asia/Jakarta';
    case 480:
      return 'Asia/Makassar';
    case 540:
      return 'Asia/Jayapura';
  }
  if (offset.inMinutes % 60 != 0 || offset.inHours.abs() > 12) return 'UTC';
  final h = offset.inHours;
  if (h == 0) return 'UTC';
  return h > 0 ? 'Etc/GMT-$h' : 'Etc/GMT+${-h}';
}

/// Waktu pengingat berikutnya: hari ini jam [hour]:[minute] kalau belum lewat, kalau sudah besok.
DateTime nextReminder(DateTime now, int hour, int minute) {
  final today = DateTime(now.year, now.month, now.day, hour, minute);
  return today.isAfter(now) ? today : DateTime(now.year, now.month, now.day + 1, hour, minute);
}

class PluginLocalNotifs implements LocalNotifs {
  final _plugin = FlutterLocalNotificationsPlugin();

  // Ikon kecil monokrom di status bar (res/drawable/ic_stat_ledgr.xml).
  static const _icon = 'ic_stat_ledgr';

  static const _reminder = NotificationDetails(
    android: AndroidNotificationDetails(
      'daily_reminder',
      'Pengingat harian',
      channelDescription: 'Pengingat untuk mencatat transaksi setiap hari',
      icon: _icon,
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static const _budget = NotificationDetails(
    android: AndroidNotificationDetails(
      'budget_alert',
      'Peringatan anggaran',
      channelDescription: 'Muncul saat anggaran kategori terpakai 80% dan 100%',
      icon: _icon,
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  bool get supported => true;

  @override
  Future<void> init() async {
    tzdata.initializeTimeZones();
    final name = zoneNameForOffset(DateTime.now().timeZoneOffset);
    tz.setLocalLocation(tz.getLocation(name));
    await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings(_icon)));
    if (kDebugMode) debugPrint('[Ledgr] notifikasi siap, zona waktu $name');
  }

  @override
  Future<bool> requestPermission() async => await _android?.requestNotificationsPermission() ?? true;

  @override
  Future<void> scheduleDailyReminder(int hour, int minute) async {
    final next = nextReminder(DateTime.now(), hour, minute);
    await _plugin.zonedSchedule(
      id: NotifIds.dailyReminder,
      title: 'Sudah catat pengeluaran hari ini?',
      body: 'Luangkan 5 detik buat catat transaksi biar laporanmu tetap akurat.',
      scheduledDate: tz.TZDateTime.from(next, tz.local),
      notificationDetails: _reminder,
      // Tidak butuh izin alarm tepat waktu; Android boleh menggeser beberapa menit.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  @override
  Future<void> cancelDailyReminder() => _plugin.cancel(id: NotifIds.dailyReminder);

  @override
  Future<void> showBudgetAlert(int id, String title, String body) =>
      _plugin.show(id: id, title: title, body: body, notificationDetails: _budget);
}

/// Platform tanpa dukungan (web) atau saat plugin gagal dimulai.
class UnsupportedLocalNotifs implements LocalNotifs {
  const UnsupportedLocalNotifs();
  @override
  bool get supported => false;
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> scheduleDailyReminder(int hour, int minute) async {}
  @override
  Future<void> cancelDailyReminder() async {}
  @override
  Future<void> showBudgetAlert(int id, String title, String body) async {}
}

/// Versi palsu untuk test: mencatat semua panggilan.
class FakeLocalNotifs implements LocalNotifs {
  FakeLocalNotifs({this.permission = true});
  bool permission;
  (int, int)? scheduled;
  final shown = <(int id, String title, String body)>[];

  @override
  bool get supported => true;
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermission() async => permission;
  @override
  Future<void> scheduleDailyReminder(int hour, int minute) async => scheduled = (hour, minute);
  @override
  Future<void> cancelDailyReminder() async => scheduled = null;
  @override
  Future<void> showBudgetAlert(int id, String title, String body) async => shown.add((id, title, body));
}
