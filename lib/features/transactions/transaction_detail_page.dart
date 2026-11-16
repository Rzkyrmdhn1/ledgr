import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../core/utils/date_fmt.dart';
import '../../data/models.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';

/// Detail satu transaksi + tombol edit dan hapus (F02).
class TransactionDetailPage extends ConsumerWidget {
  const TransactionDetailPage({super.key, required this.txnId});

  final String txnId;

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus transaksi?'),
        content: const Text(
          'Saldo kantong akan dihitung ulang. Kamu masih bisa mengurungkan sesaat setelah menghapus.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          TextButton(
            key: const Key('confirm_delete'),
            onPressed: () => Navigator.pop(context, true),
            child: Text('Hapus', style: TextStyle(color: context.ledgr.expense)),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final notifier = ref.read(ledgerProvider.notifier);
    final removed = notifier.deleteTxn(txnId);
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    context.pop();
    if (removed != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Transaksi dihapus'),
            action: SnackBarAction(label: 'Urungkan', onPressed: () => notifier.restoreTxn(removed)),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider);
    final t = ledger.txnById(txnId);
    if (t == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: EmptyState(
            icon: Icons.help_outline_rounded,
            title: 'Transaksi tidak ditemukan',
            message: 'Mungkin sudah dihapus.',
          ),
        ),
      );
    }
    final c = context.ledgr;
    final cat = ledger.categoryById(t.categoryId);
    final wallet = ledger.walletById(t.walletId);
    final toWallet = ledger.walletById(t.toWalletId);
    final (label, color, icon) = switch (t.type) {
      TxnType.expense => ('Pengeluaran', c.expense, iconFor(cat?.iconKey ?? 'lainnya')),
      TxnType.income => ('Pemasukan', c.income, iconFor(cat?.iconKey ?? 'lainnya')),
      TxnType.transfer => ('Transfer', c.transfer, iconFor('transfer')),
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail transaksi'),
        actions: [
          IconButton(
            key: const Key('edit_txn'),
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => context.pushReplacement(Routes.addWith(editId: t.id)),
          ),
          IconButton(
            key: const Key('delete_txn'),
            tooltip: 'Hapus',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _confirmDelete(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(Gap.lg),
        children: [
          SurfaceCard(
            padding: const EdgeInsets.all(Gap.xl),
            child: Column(
              children: [
                IconBubble(icon: icon, color: cat != null ? Color(cat.color) : color, size: 64),
                const SizedBox(height: Gap.md),
                Text(
                  label,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: Gap.xs),
                AmountText(
                  t.type == TxnType.expense ? -t.amount : t.amount,
                  withSign: t.type == TxnType.income,
                  key: const Key('detail_amount'),
                  style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
                ),
                if (t.note.isNotEmpty) ...[
                  const SizedBox(height: Gap.sm),
                  Text(
                    '"${t.note}"',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.muted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Gap.lg),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: Gap.sm),
            child: Column(
              children: [
                if (t.type != TxnType.transfer) _Row('Kategori', cat?.name ?? '-'),
                if (t.type == TxnType.transfer) ...[
                  _Row('Dari kantong', wallet?.name ?? '-'),
                  _Row('Ke kantong', toWallet?.name ?? '-'),
                ] else
                  _Row('Kantong', wallet?.name ?? '-'),
                _Row('Tanggal', '${kWeekdayLong[t.date.weekday - 1]}, ${formatDate(t.date)}'),
                _Row('Jam', formatTime(t.date)),
              ],
            ),
          ),
          const SizedBox(height: Gap.lg),
          SurfaceCard(
            onTap: () => showSoon(context, 'Lampiran foto struk', 'minggu 3'),
            child: Row(
              children: [
                Icon(Icons.receipt_rounded, color: c.muted),
                const SizedBox(width: Gap.md),
                const Expanded(child: Text('Lampirkan foto struk')),
                const SoonBadge('Segera'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
      child: Row(
        children: [
          Text(label, style: TextStyle(color: context.ledgr.muted)),
          const SizedBox(width: Gap.lg),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
