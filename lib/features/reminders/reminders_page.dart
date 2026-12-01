import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets/common.dart';
import '../../state/reminders.dart';

/// Pengingat harian (F39) dan peringatan anggaran (F17), lewat notifikasi lokal.
class RemindersPage extends ConsumerWidget {
  const RemindersPage({super.key});

  static String messageFor(NotifResult r) => switch (r) {
    NotifResult.ok => '',
    NotifResult.denied => 'Izin notifikasi ditolak. Aktifkan di Pengaturan HP → Aplikasi → Ledgr → Notifikasi.',
    NotifResult.unsupported => 'Notifikasi hanya tersedia di aplikasi Android.',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(reminderProvider);
    final n = ref.read(reminderProvider.notifier);
    final supported = ref.watch(localNotifsProvider).supported;
    final muted = context.ledgr.muted;

    void report(NotifResult r) {
      if (r == NotifResult.ok || !context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(messageFor(r))));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Pengingat & notifikasi')),
      body: ListView(
        padding: const EdgeInsets.all(Gap.lg),
        children: [
          if (!supported)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.md),
              child: Text(
                'Kamu sedang membuka Ledgr di browser. Notifikasi hanya muncul di aplikasi Android (APK).',
                key: const Key('notif_unsupported'),
                style: TextStyle(color: context.ledgr.warning, fontWeight: FontWeight.w600),
              ),
            ),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: Column(
              children: [
                SwitchListTile(
                  key: const Key('reminder_switch'),
                  value: s.enabled,
                  onChanged: (v) async => report(await n.setEnabled(v)),
                  secondary: Icon(Icons.alarm_rounded, color: context.colors.primary),
                  title: const Text('Pengingat harian', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('"Sudah catat pengeluaran hari ini?"', style: TextStyle(color: muted)),
                ),
                ListTile(
                  key: const Key('reminder_time'),
                  enabled: s.enabled,
                  minTileHeight: 56,
                  leading: Icon(Icons.schedule_rounded, color: context.colors.primary),
                  title: const Text('Jam pengingat', style: TextStyle(fontWeight: FontWeight.w600)),
                  trailing: Text(s.timeLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: s.hour, minute: s.minute),
                      helpText: 'Pilih jam pengingat',
                      builder: (context, child) =>
                          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
                    );
                    if (t != null) await n.setTime(t.hour, t.minute);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: SwitchListTile(
              key: const Key('budget_alert_switch'),
              value: s.budgetAlerts,
              onChanged: (v) async => report(await n.setBudgetAlerts(v)),
              secondary: Icon(Icons.notifications_active_rounded, color: context.colors.primary),
              title: const Text('Peringatan anggaran', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('Muncul saat anggaran kategori terpakai 80% dan 100%', style: TextStyle(color: muted)),
            ),
          ),
          const SizedBox(height: Gap.md),
          Text(
            'Semua notifikasi dibuat langsung di HP (tanpa internet). Android bisa menggeser jam pengingat '
            'beberapa menit untuk menghemat baterai.',
            style: TextStyle(color: muted, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}
