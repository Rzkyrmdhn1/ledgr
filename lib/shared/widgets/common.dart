import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../core/utils/currency.dart';
import '../../core/utils/date_fmt.dart';
import '../../data/models.dart';
import '../../state/providers.dart';

/// Nominal Rupiah yang mengikuti pengaturan "sembunyikan nominal" (F38).
class AmountText extends ConsumerWidget {
  const AmountText(this.amount, {super.key, this.style, this.withSign = false, this.color});

  final int amount;
  final TextStyle? style;
  final bool withSign;
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(settingsProvider.select((s) => s.hideAmounts));
    return Text(
      hidden ? kHiddenAmount : formatRupiah(amount, withSign: withSign),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: (style ?? const TextStyle()).copyWith(fontFeatures: kTabular, color: color),
    );
  }
}

/// Ikon bulat berwarna untuk kategori/kantong.
class IconBubble extends StatelessWidget {
  const IconBubble({super.key, required this.icon, required this.color, this.size = 44});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(size * 0.36)),
      child: Icon(icon, color: color, size: size * 0.52),
    );
  }
}

/// Satu baris transaksi di beranda dan riwayat.
class TxnTile extends ConsumerWidget {
  const TxnTile({super.key, required this.txn, this.showDate = false});

  final Txn txn;
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider);
    final cat = ledger.categoryById(txn.categoryId);
    final wallet = ledger.walletById(txn.walletId);
    final c = context.ledgr;

    final String title;
    final IconData icon;
    final Color color;
    final Color amountColor;
    final int signed;
    switch (txn.type) {
      case TxnType.transfer:
        title = 'Transfer';
        icon = iconFor('transfer');
        color = c.transfer;
        amountColor = c.transfer;
        signed = txn.amount;
      case TxnType.income:
        title = cat?.name ?? 'Pemasukan';
        icon = iconFor(cat?.iconKey ?? 'lainnya');
        color = Color(cat?.color ?? 0xFF94A3B8);
        amountColor = c.income;
        signed = txn.amount;
      case TxnType.expense:
        title = cat?.name ?? 'Pengeluaran';
        icon = iconFor(cat?.iconKey ?? 'lainnya');
        color = Color(cat?.color ?? 0xFF94A3B8);
        amountColor = context.colors.onSurface;
        signed = -txn.amount;
    }

    final subtitleParts = <String>[
      if (txn.note.isNotEmpty) txn.note,
      if (txn.type == TxnType.transfer)
        '${wallet?.name ?? '-'} → ${ledger.walletById(txn.toWalletId)?.name ?? '-'}'
      else
        wallet?.name ?? '-',
    ];

    return InkWell(
      key: Key('txn_${txn.id}'),
      onTap: () => context.push(Routes.txn(txn.id)),
      borderRadius: BorderRadius.circular(Radii.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
        child: Row(
          children: [
            IconBubble(icon: icon, color: color),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.muted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Gap.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AmountText(
                  signed,
                  withSign: txn.type == TxnType.income,
                  color: amountColor,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(
                  showDate ? formatDate(txn.date) : formatTime(txn.date),
                  style: TextStyle(color: c.muted, fontSize: 12),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Judul bagian + tombol "Lihat semua" opsional.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xl, Gap.sm, Gap.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: Text(action!),
            ),
        ],
      ),
    );
  }
}

/// Tampilan saat data kosong (F37).
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.xxl, vertical: Gap.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [primary.withValues(alpha: 0.25), primary.withValues(alpha: 0.05)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Icon(icon, size: 44, color: primary),
          ),
          const SizedBox(height: Gap.lg),
          Text(title, textAlign: TextAlign.center, style: context.text.titleMedium),
          const SizedBox(height: Gap.xs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.ledgr.muted),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: Gap.lg),
            FilledButton.tonal(
              onPressed: onAction,
              style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

/// Logo Ledgr: huruf "L" dengan tiga batang grafik.
class LedgrLogo extends StatelessWidget {
  const LedgrLogo({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    // Ikon aplikasi (F47): gambar yang sama dengan ikon launcher Android.
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.26),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2EE59D).withValues(alpha: 0.22),
            blurRadius: size * 0.35,
            offset: Offset(0, size * 0.1),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/icon/ledgr_icon_512.png',
        key: const Key('ledgr_logo'),
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'Logo Ledgr',
      ),
    );
  }
}

/// Lencana kecil "Soon" untuk fitur yang belum tersedia.
class SoonBadge extends StatelessWidget {
  const SoonBadge(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: context.ledgr.warning.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: context.ledgr.warning),
      ),
    );
  }
}

/// Kartu permukaan standar.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({super.key, required this.child, this.padding = const EdgeInsets.all(Gap.lg), this.onTap});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.ledgr.card,
      borderRadius: BorderRadius.circular(Radii.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.lg),
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Menampilkan snackbar untuk fitur yang belum tersedia (lencana "Soon").
void showSoon(BuildContext context, String feature) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$feature segera hadir. Soon!')));
}

/// Label untuk mode buku.
String modeLabel(BookMode m) => m == BookMode.business ? 'Usaha' : 'Pribadi';
