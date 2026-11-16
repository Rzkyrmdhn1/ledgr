import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palettes.dart';
import '../../data/models.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';

/// Profil & pengaturan: tema terang/gelap (F34), pilihan palet Color Hunt,
/// sembunyikan nominal (F38), pindah buku Pribadi/Usaha (F48), dan menu fitur lain.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider);
    final settings = ref.watch(settingsProvider);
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
                      Text('Mode tamu (data di HP ini)', style: TextStyle(color: context.ledgr.muted, fontSize: 12)),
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
                ..showSnackBar(SnackBar(content: Text('Pindah ke buku ${modeLabel(next)} (data contoh)')));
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
                const SizedBox(height: Gap.lg),
                const Text('Palet warna (dari Color Hunt)', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: Gap.sm),
                for (final p in kPalettes)
                  _PaletteOption(
                    palette: p,
                    selected: settings.paletteId == p.id,
                    onTap: () => notifier.setPalette(p.id),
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

          // ---------- Segera ----------
          const _Header('Akun & data'),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: Column(
              children: [
                _MenuTile(
                  icon: Icons.cloud_upload_rounded,
                  label: 'Login & backup cloud',
                  badge: 'Minggu 2',
                  onTap: () => showSoon(context, 'Login & backup', 'minggu 2'),
                ),
                _MenuTile(
                  icon: Icons.picture_as_pdf_rounded,
                  label: 'Ekspor laporan PDF',
                  badge: 'Minggu 3',
                  onTap: () => showSoon(context, 'Ekspor PDF', 'minggu 3'),
                ),
                _MenuTile(
                  icon: Icons.lock_rounded,
                  label: 'Kunci PIN & sidik jari',
                  badge: 'Minggu 3',
                  onTap: () => showSoon(context, 'Kunci aplikasi', 'minggu 3'),
                ),
                _MenuTile(
                  icon: Icons.alarm_rounded,
                  label: 'Pengingat harian',
                  badge: 'Minggu 3',
                  onTap: () => showSoon(context, 'Pengingat harian', 'minggu 3'),
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.xl),
          Center(
            child: Text(
              'Ledgr v0.1.0 · prototype minggu 1\nFont: Plus Jakarta Sans (SIL Open Font License)',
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

class _PaletteOption extends StatelessWidget {
  const _PaletteOption({required this.palette, required this.selected, required this.onTap});
  final LedgrPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: InkWell(
        key: Key('palette_${palette.id}'),
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(Gap.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(
              color: selected ? context.colors.primary : context.colors.outline,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Row(children: [for (final s in palette.swatches) Container(width: 22, height: 36, color: s)]),
              ),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Text(palette.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (selected) Icon(Icons.check_circle_rounded, color: context.colors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.icon, required this.label, required this.onTap, this.badge});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      minTileHeight: 56,
      leading: Icon(icon, color: context.colors.primary),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: badge != null ? SoonBadge(badge!) : const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
