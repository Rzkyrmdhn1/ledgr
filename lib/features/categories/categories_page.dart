import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../data/models.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';
import '../manage/editors.dart';

/// Daftar kategori (F13) + tambah/ubah/hapus kategori sendiri (F14).
class CategoriesPage extends ConsumerWidget {
  const CategoriesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider);
    final business = ledger.book.isBusiness;
    Widget grid(TxnType type) {
      final cats = ledger.categories.where((c) => c.type == type).toList();
      return GridView.builder(
        padding: const EdgeInsets.all(Gap.lg),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: Gap.md,
          crossAxisSpacing: Gap.md,
          childAspectRatio: 0.95,
        ),
        itemCount: cats.length,
        itemBuilder: (context, i) {
          final c = cats[i];
          return SurfaceCard(
            key: Key('category_card_${c.id}'),
            onTap: () => showCategoryEditor(context, type: type, category: c),
            padding: const EdgeInsets.all(Gap.sm),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconBubble(icon: iconFor(c.iconKey), color: Color(c.color), size: 48),
                const SizedBox(height: Gap.sm),
                Text(
                  c.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                if (c.group == CostGroup.cogs)
                  Text('HPP', style: TextStyle(fontSize: 10.5, color: context.ledgr.muted)),
              ],
            ),
          );
        },
      );
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Kategori'),
          bottom: TabBar(
            tabs: [
              Tab(text: business ? 'Biaya' : 'Pengeluaran'),
              Tab(text: business ? 'Pendapatan' : 'Pemasukan'),
            ],
          ),
        ),
        // Builder: butuh context di bawah DefaultTabController untuk tahu tab aktif.
        floatingActionButton: Builder(
          builder: (context) => FloatingActionButton.extended(
            key: const Key('fab_category'),
            onPressed: () => showCategoryEditor(
              context,
              type: DefaultTabController.of(context).index == 0 ? TxnType.expense : TxnType.income,
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Kategori'),
          ),
        ),
        body: TabBarView(children: [grid(TxnType.expense), grid(TxnType.income)]),
      ),
    );
  }
}
