import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palettes.dart';
import '../../data/models.dart';
import '../lock/lock_service.dart';
import '../report/export_sheet.dart';
import '../../state/reminders.dart';
import '../../state/sync.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';

/// Profil & pengaturan: tema terang/gelap (F34), pilihan 8 tema warna,
/// sembunyikan nominal (F38), pindah buku Pribadi/Usaha (F48), dan menu fitur lain.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider);
    final settings = ref.watch(settingsProvider);
    final user = ref.watch(authProvider);
    final sync = ref.watch(syncProvider);
    final lockOn = ref.watch(lockProvider.select((s) => s.enabled));
    final reminder = ref.watch(reminderProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final book = ledger.book;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: ListView(
        key: const Key('profile_list'),
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, 120),
        children: [
          // ---------- Kartu profil ----------
          SurfaceCard(
            child: Row(
              children: [
                const LedgrLogo(size: 56),
                const SizedBox(width: Gap.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(book.ownerName, style: context.text.titleLarge),
                      Text('${book.name} · ${modeLabel(book.mode)}', style: TextStyle(color: context.ledgr.muted)),
                      const SizedBox(height: 2),
                      Text(
                        user == null ? 'Mode tamu (data di HP ini)' : 'Masuk sebagai ${user.email}',
                        key: const Key('profile_account_status'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: context.ledgr.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
          OutlinedButton.icon(
            key: const Key('switch_book'),
            onPressed: () {
              final next = book.isBusiness ? BookMode.personal : BookMode.business;
              ref.read(ledgerProvider.notifier).switchMode(next);
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text('Pindah ke buku ${modeLabel(next)}')));
            },
            icon: Icon(book.isBusiness ? Icons.person_rounded : Icons.storefront_rounded),
            label: Text(book.isBusiness ? 'Pindah ke buku Pribadi' : 'Pindah ke buku Usaha'),
          ),

          // ---------- Tampilan ----------
          const _Header('Tampilan'),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Tema', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: Gap.sm),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    key: const Key('theme_selector'),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('Sistem'),
                        icon: Icon(Icons.brightness_auto_rounded),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Terang'),
                        icon: Icon(Icons.light_mode_rounded),
                      ),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Gelap'), icon: Icon(Icons.dark_mode_rounded)),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (s) => notifier.setThemeMode(s.first),
                    style: SegmentedButton.styleFrom(minimumSize: const Size(0, 48)),
                  ),
                ),
                const SizedBox(height: Gap.md),
                // Satu baris saja; daftar palet dibuka di lembar bawah supaya halaman tetap rapi.
                ListTile(
                  key: const Key('palette_picker'),
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 56,
                  title: const Text('Tema warna', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(paletteById(settings.paletteId).name, style: TextStyle(color: context.ledgr.muted)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SwatchStrip(palette: paletteById(settings.paletteId), width: 72, height: 24),
                      const SizedBox(width: Gap.xs),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  onTap: () => _openPalettePicker(context, ref),
                ),
                const Divider(height: Gap.xl),
                SwitchListTile(
                  key: const Key('hide_switch'),
                  contentPadding: EdgeInsets.zero,
                  value: settings.hideAmounts,
                  onChanged: (_) => notifier.toggleHideAmounts(),
                  title: const Text('Sembunyikan nominal', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('Aman dibuka di tempat umum', style: TextStyle(color: context.ledgr.muted)),
                ),
              ],
            ),
          ),

          // ---------- Kelola ----------
          const _Header('Kelola'),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: Column(
              children: [
                _MenuTile(
                  icon: Icons.account_balance_wallet_rounded,
                  label: 'Kantong',
                  onTap: () => context.push(Routes.wallets),
                ),
                _MenuTile(
                  icon: Icons.category_rounded,
                  label: 'Kategori',
                  onTap: () => context.push(Routes.categories),
                ),
                _MenuTile(icon: Icons.pie_chart_rounded, label: 'Anggaran', onTap: () => context.push(Routes.budget)),
                _MenuTile(
                  icon: Icons.savings_rounded,
                  label: 'Target tabungan',
                  onTap: () => context.push(Routes.goals),
                ),
                _MenuTile(
                  icon: Icons.handshake_rounded,
                  label: 'Utang & piutang',
                  onTap: () => context.push(Routes.debts),
                ),
              ],
            ),
          ),

          // ---------- Akun & fitur berikutnya ----------
          const _Header('Akun & data'),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: Column(
              children: [
                _MenuTile(
                  key: const Key('menu_account'),
                  icon: Icons.account_circle_rounded,
                  label: user == null ? 'Masuk / daftar akun' : 'Akun (${user.email})',
                  onTap: () => context.push(Routes.account),
                ),
                _MenuTile(
                  key: const Key('menu_backup'),
                  icon: Icons.cloud_upload_rounded,
                  label: 'Backup & pulihkan cloud',
                  status: user == null
                      ? 'Masuk dulu'
                      : (sync.ownerUserId != user.id ? 'Belum terhubung' : (sync.pending ? 'Belum di-backup' : 'Aman')),
                  onTap: () => context.push(Routes.account),
                ),
                _MenuTile(
                  key: const Key('menu_pdf'),
                  icon: Icons.picture_as_pdf_rounded,
                  label: 'Ekspor laporan PDF',
                  onTap: () => showExportSheet(context),
                ),
                _MenuTile(
                  key: const Key('menu_lock'),
                  icon: Icons.lock_rounded,
                  label: 'Kunci PIN & sidik jari',
                  status: lockOn ? 'Aktif' : 'Mati',
                  onTap: () => context.push(Routes.security),
                ),
                _MenuTile(
                  key: const Key('menu_reminder'),
                  icon: Icons.alarm_rounded,
                  label: 'Pengingat & notifikasi',
                  status: reminder.enabled ? reminder.timeLabel : 'Mati',
                  onTap: () => context.push(Routes.reminders),
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.xl),
          Center(
            child: Text(
              'Ledgr v1.0.0\nFont: Plus Jakarta Sans (SIL Open Font License)',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.ledgr.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Gap.xs, Gap.xl, 0, Gap.sm),
    child: Text(text, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
  );
}

/// Lembar bawah berisi semua palet dalam grid 2 kolom.
void _openPalettePicker(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final current = ref.watch(settingsProvider.select((s) => s.paletteId));
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Pilih tema warna', style: context.text.titleMedium),
                const SizedBox(height: 2),
                Text(
                  '${kPalettes.length} palet · berlaku untuk mode terang dan gelap',
                  style: TextStyle(color: context.ledgr.muted, fontSize: 12.5),
                ),
                const SizedBox(height: Gap.md),
                Flexible(
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    mainAxisSpacing: Gap.md,
                    crossAxisSpacing: Gap.md,
                    childAspectRatio: 1.45,
                    children: [
                      for (final p in kPalettes)
                        _PaletteCard(
                          palette: p,
                          selected: current == p.id,
                          onTap: () => ref.read(settingsProvider.notifier).setPalette(p.id),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Deret 4 warna palet dengan garis tepi, supaya warna gelap tetap terlihat di latar gelap.
class SwatchStrip extends StatelessWidget {
  const SwatchStrip({super.key, required this.palette, this.width = 96, this.height = 28});
  final LedgrPalette palette;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.colors.outline),
      ),
      clipBehavior: Clip.antiAlias,
      // stretch: tiap kotak warna setinggi strip (tanpa ini tingginya 0 dan tidak terlihat).
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final c in palette.swatches) Expanded(child: ColoredBox(color: c))],
      ),
    );
  }
}

class _PaletteCard extends StatelessWidget {
  const _PaletteCard({required this.palette, required this.selected, required this.onTap});
  final LedgrPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    return Material(
      color: context.colors.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(Radii.md),
      child: InkWell(
        key: Key('palette_${palette.id}'),
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(Gap.sm),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(color: selected ? primary : Colors.transparent, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Pratinjau mini kartu saldo dengan gradien palet.
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(Gap.sm),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(Radii.sm),
                    gradient: LinearGradient(colors: palette.cardGradient),
                  ),
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: SwatchStrip(palette: palette, width: 64, height: 16),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      palette.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  if (selected) Icon(Icons.check_circle_rounded, color: primary, size: 18),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({super.key, required this.icon, required this.label, required this.onTap, this.status});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Keterangan singkat di kanan (misal "Aktif", "20.00").
  final String? status;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      minTileHeight: 56,
      leading: Icon(icon, color: context.colors.primary),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status != null) Text(status!, style: TextStyle(color: context.ledgr.muted, fontSize: 12.5)),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
      onTap: onTap,
    );
  }
}
