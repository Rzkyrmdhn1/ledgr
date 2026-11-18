import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../core/utils/date_fmt.dart';
import '../../data/finance_calc.dart';
import '../../data/models.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';
import 'txn_actions.dart';

/// Riwayat transaksi per hari (F05) + cari & filter (F06) + geser untuk hapus
/// dengan konfirmasi dan tombol Urungkan (F02, masukan #4) + tahan untuk menu
/// aksi cepat (masukan #5).
class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  final _search = TextEditingController();
  TxnType? _type;
  String? _categoryId;
  String? _walletId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _hasAdvancedFilter => _categoryId != null || _walletId != null;

  /// Dipanggil saat baris digeser sampai ujung: tanya dulu sebelum menghapus
  /// (masukan #4: supaya tidak terhapus karena tidak sengaja tergeser).
  /// Mengembalikan true hanya kalau benar-benar terhapus; kalau Batal, baris
  /// kembali ke tempatnya.
  Future<bool> _confirmSwipe(Txn t) async {
    final messenger = ScaffoldMessenger.of(context);
    final blocked = deleteBlockedReason(ref, t);
    if (blocked != null) {
      HapticFeedback.heavyImpact();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(blocked)));
      return false;
    }
    if (!await confirmDeleteTxn(context)) return false;
    return deleteTxnWithUndo(ref, messenger, t);
  }

  Future<void> _openFilter(Ledger ledger) async {
    String? cat = _categoryId;
    String? wallet = _walletId;
    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Filter', style: context.text.titleMedium),
                const SizedBox(height: Gap.md),
                const Text('Kategori', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: Gap.sm),
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.sm,
                  children: [
                    for (final c in ledger.categories)
                      FilterChip(
                        key: Key('fcat_${c.id}'),
                        avatar: Icon(iconFor(c.iconKey), size: 16, color: Color(c.color)),
                        label: Text(c.name),
                        selected: cat == c.id,
                        onSelected: (s) => setSheet(() => cat = s ? c.id : null),
                      ),
                  ],
                ),
                const SizedBox(height: Gap.lg),
                const Text('Kantong', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: Gap.sm),
                Wrap(
                  spacing: Gap.sm,
                  children: [
                    for (final w in ledger.wallets)
                      FilterChip(
                        label: Text(w.name),
                        selected: wallet == w.id,
                        onSelected: (s) => setSheet(() => wallet = s ? w.id : null),
                      ),
                  ],
                ),
                const SizedBox(height: Gap.xl),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setSheet(() {
                          cat = null;
                          wallet = null;
                        }),
                        child: const Text('Reset'),
                      ),
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: FilledButton(
                        key: const Key('filter_apply'),
                        onPressed: () => Navigator.pop(context, true),
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                        child: const Text('Terapkan'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (applied == true) {
      setState(() {
        _categoryId = cat;
        _walletId = wallet;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(ledgerProvider);
    final today = ref.watch(clockProvider)();
    final results = FinanceCalc.filter(
      ledger,
      query: _search.text,
      type: _type,
      categoryId: _categoryId,
      walletId: _walletId,
    );
    final groups = FinanceCalc.groupByDay(results);
    final c = context.ledgr;

    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('search_field'),
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Cari catatan, kategori, nominal…',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Hapus pencarian',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => setState(_search.clear),
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Badge(
                  isLabelVisible: _hasAdvancedFilter,
                  smallSize: 10,
                  child: IconButton.filledTonal(
                    key: const Key('filter_button'),
                    tooltip: 'Filter',
                    constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                    onPressed: () => _openFilter(ledger),
                    icon: const Icon(Icons.tune_rounded),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 56,
            child: ListView(
              key: const Key('type_chips'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.sm),
              children: [
                for (final entry in <(String, TxnType?)>[
                  ('Semua', null),
                  ('Pengeluaran', TxnType.expense),
                  ('Pemasukan', TxnType.income),
                  ('Transfer', TxnType.transfer),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: Gap.sm),
                    child: ChoiceChip(
                      key: Key('chip_${entry.$2?.name ?? 'all'}'),
                      label: Text(entry.$1),
                      selected: _type == entry.$2,
                      onSelected: (_) => setState(() => _type = entry.$2),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: groups.isEmpty
                ? SingleChildScrollView(
                    child: EmptyState(
                      key: const Key('history_empty'),
                      icon: Icons.search_off_rounded,
                      title: ledger.txns.isEmpty ? 'Riwayat masih kosong' : 'Tidak ada yang cocok',
                      message: ledger.txns.isEmpty
                          ? 'Transaksi yang kamu catat akan muncul di sini.'
                          : 'Coba kata kunci lain atau reset filter.',
                    ),
                  )
                : ListView.builder(
                    key: const Key('history_list'),
                    padding: const EdgeInsets.only(bottom: 120),
                    itemCount: groups.length,
                    itemBuilder: (context, i) {
                      final g = groups[i];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.lg, Gap.xs),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    formatDayHeader(g.day, today),
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                AmountText(
                                  g.net,
                                  withSign: true,
                                  color: g.net >= 0 ? c.income : c.muted,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                          for (final t in g.txns)
                            Dismissible(
                              key: ValueKey('dismiss_${t.id}'),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: Gap.xl),
                                color: c.expense.withValues(alpha: 0.15),
                                child: Icon(Icons.delete_rounded, color: c.expense),
                              ),
                              // Penghapusan sudah terjadi di confirmDismiss (setelah dialog).
                              confirmDismiss: (_) => _confirmSwipe(t),
                              child: TxnQuickActions(
                                txn: t,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
                                  child: TxnTile(txn: t),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
