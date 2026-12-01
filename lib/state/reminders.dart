import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/currency.dart';
import '../data/finance_calc.dart';
import '../data/local/ledger_store.dart';
import '../services/notifications.dart';
import 'providers.dart';

/// Layanan notifikasi. Di `main.dart` diganti [PluginLocalNotifs] (Android).
final localNotifsProvider = Provider<LocalNotifs>((ref) => const UnsupportedLocalNotifs());

class ReminderState {
  const ReminderState({this.enabled = false, this.hour = 20, this.minute = 0, this.budgetAlerts = true});

  /// Pengingat harian (F39).
  final bool enabled;
  final int hour;
  final int minute;

  /// Peringatan anggaran 80% dan 100% (F17).
  final bool budgetAlerts;

  /// "20.00"
  String get timeLabel => '${hour.toString().padLeft(2, '0')}.${minute.toString().padLeft(2, '0')}';

  ReminderState copyWith({bool? enabled, int? hour, int? minute, bool? budgetAlerts}) => ReminderState(
    enabled: enabled ?? this.enabled,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    budgetAlerts: budgetAlerts ?? this.budgetAlerts,
  );
}

/// Hasil mengaktifkan notifikasi.
enum NotifResult { ok, denied, unsupported }

/// Pengaturan notifikasi + pemantau anggaran.
class ReminderNotifier extends Notifier<ReminderState> {
  LocalNotifs get _notifs => ref.read(localNotifsProvider);
  LedgerStore get _store => ref.read(ledgerStoreProvider);

  @override
  ReminderState build() {
    final s = ref.read(bootDataProvider).settings;
    final (h, m) = _parseTime(s[SettingKeys.reminderTime]);
    final initial = ReminderState(
      enabled: s[SettingKeys.reminderEnabled] == 'true',
      hour: h,
      minute: m,
      budgetAlerts: s[SettingKeys.budgetAlerts] != 'false',
    );

    // Peringatan anggaran: bandingkan buku sebelum dan sesudah tiap perubahan.
    ref.listen(ledgerProvider, (prev, next) {
      if (prev == null || identical(prev, next) || prev.book.id != next.book.id || !state.budgetAlerts) return;
      final month = ref.read(clockProvider)();
      for (final u in FinanceCalc.budgetCrossings(prev, next, month)) {
        final pct = (u.ratio * 100).round();
        final over = FinanceCalc.budgetThreshold(u.ratio) == 100;
        unawaited(
          _alert(
            NotifIds.budget(u.category.id),
            over ? 'Anggaran ${u.category.name} terlampaui' : 'Anggaran ${u.category.name} sudah $pct%',
            'Terpakai ${formatRupiah(u.used)} dari ${formatRupiah(u.limit)} bulan ini.'
            '${over ? ' Saatnya rem pengeluaran.' : ' Rem dikit, ya.'}',
          ),
        );
      }
    });

    // Pastikan jadwal pengingat ada lagi setelah aplikasi dipasang ulang/diperbarui.
    if (initial.enabled) unawaited(_notifs.scheduleDailyReminder(initial.hour, initial.minute));
    return initial;
  }

  /// Izin diminta saat peringatan pertama benar-benar dibutuhkan (Android 13+).
  /// Kalau izin sudah ada, Android langsung menjawab tanpa dialog.
  Future<void> _alert(int id, String title, String body) async {
    if (!_notifs.supported || !await _notifs.requestPermission()) return;
    await _notifs.showBudgetAlert(id, title, body);
  }

  static (int, int) _parseTime(String? v) {
    final parts = (v ?? '').split(':');
    final h = parts.isNotEmpty ? int.tryParse(parts[0]) : null;
    final m = parts.length > 1 ? int.tryParse(parts[1]) : null;
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return (20, 0);
    return (h, m);
  }

  Future<NotifResult> setEnabled(bool on) async {
    if (on) {
      if (!_notifs.supported) return NotifResult.unsupported;
      if (!await _notifs.requestPermission()) return NotifResult.denied;
      await _notifs.scheduleDailyReminder(state.hour, state.minute);
    } else {
      await _notifs.cancelDailyReminder();
    }
    state = state.copyWith(enabled: on);
    await _store.saveSetting(SettingKeys.reminderEnabled, '$on');
    return NotifResult.ok;
  }

  Future<void> setTime(int hour, int minute) async {
    state = state.copyWith(hour: hour, minute: minute);
    await _store.saveSetting(SettingKeys.reminderTime, '$hour:$minute');
    if (state.enabled) await _notifs.scheduleDailyReminder(hour, minute);
  }

  Future<NotifResult> setBudgetAlerts(bool on) async {
    if (on) {
      if (!_notifs.supported) return NotifResult.unsupported;
      if (!await _notifs.requestPermission()) return NotifResult.denied;
    }
    state = state.copyWith(budgetAlerts: on);
    await _store.saveSetting(SettingKeys.budgetAlerts, '$on');
    return NotifResult.ok;
  }
}

final reminderProvider = NotifierProvider<ReminderNotifier, ReminderState>(ReminderNotifier.new);
