import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../core/utils/date_fmt.dart';
import '../../data/finance_calc.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';
import '../manage/editors.dart';

/// Anggaran bulanan per kategori (F16).
/// Warna progres: hijau (< 80%), kuning (80-99%), merah (>= 100%).
class BudgetPage extends ConsumerWidget {
  const BudgetPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider);
    final today = ref.watch(clockProvider)();
    final usages = FinanceCalc.budgetUsages(ledger, today);
    final totalLimit = usages.fold(0, (s, u) => s + u.limit);
    final totalUsed = usages.fold(0, (s, u) => s + u.used);

    return Scaffold(
      appBar: AppBar(title: const Text('Anggaran')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('fab_budget'),
        onPressed: () => showBudgetEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Anggaran'),
      ),
      body: usages.isEmpty
          ? const Center(
              child: EmptyState(
                icon: Icons.pie_chart_outline_rounded,
                title: 'Belum ada anggaran',
                message: 'Batasi pengeluaran per kategori supaya nggak boncos.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, 96),
              children: [
                Text(formatMonthYear(today), style: TextStyle(color: context.ledgr.muted)),
                const SizedBox(height: Gap.sm),
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Terpakai dari total anggaran'),
                      const SizedBox(height: Gap.xs),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          AmountText(totalUsed, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Row(
                                children: [
                                  Text('/ ', style: TextStyle(color: context.ledgr.muted)),
                                  Flexible(
                                    child: AmountText(totalLimit, style: TextStyle(color: context.ledgr.muted)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Gap.md),
                      _Bar(
                        ratio: totalLimit == 0 ? 0 : totalUsed / totalLimit,
                        status: FinanceCalc.budgetStatus(totalLimit == 0 ? 0 : totalUsed / totalLimit),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.lg),
                for (final u in usages) ...[
                  SurfaceCard(
                    onTap: () => showBudgetEditor(context, categoryId: u.category.id),
                    child: BudgetProgressRow(usage: u),
                  ),
                  const SizedBox(height: Gap.md),
                ],
              ],
            ),
    );
  }
}

Color budgetColor(BuildContext context, BudgetStatus s) => switch (s) {
  BudgetStatus.safe => context.ledgr.income,
  BudgetStatus.warning => context.ledgr.warning,
  BudgetStatus.over => context.ledgr.expense,
};

/// Satu baris anggaran: ikon kategori, nama, progres, sisa.
class BudgetProgressRow extends StatelessWidget {
  const BudgetProgressRow({super.key, required this.usage, this.compact = false});

  final BudgetUsage usage;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = budgetColor(context, usage.status);
    final pct = (usage.ratio * 100).round();
    final statusText = switch (usage.status) {
      BudgetStatus.safe => 'Aman',
      BudgetStatus.warning => 'Hampir habis',
      BudgetStatus.over => 'Lewat batas',
    };
    return Column(
      key: Key('budget_${usage.category.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconBubble(
              icon: iconFor(usage.category.iconKey),
              color: Color(usage.category.color),
              size: compact ? 36 : 44,
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(usage.category.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Row(
                    children: [
                      Flexible(
                        child: AmountText(usage.used, style: TextStyle(color: context.ledgr.muted, fontSize: 12.5)),
                      ),
                      Text(' / ', style: TextStyle(color: context.ledgr.muted, fontSize: 12.5)),
                      Flexible(
                        child: AmountText(usage.limit, style: TextStyle(color: context.ledgr.muted, fontSize: 12.5)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$pct%',
                  style: TextStyle(fontWeight: FontWeight.w800, color: color),
                ),
                Text(statusText, style: TextStyle(fontSize: 11.5, color: color)),
              ],
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        _Bar(ratio: usage.ratio, status: usage.status),
        if (!compact) ...[
          const SizedBox(height: Gap.sm),
          Row(
            children: [
              Text(
                usage.remaining >= 0 ? 'Sisa ' : 'Kelebihan ',
                style: TextStyle(color: context.ledgr.muted, fontSize: 12.5),
              ),
              AmountText(
                usage.remaining.abs(),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: usage.remaining >= 0 ? null : color,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.ratio, required this.status});
  final double ratio;
  final BudgetStatus status;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.pill),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: ratio.clamp(0, 1).toDouble()),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: 10,
          backgroundColor: context.colors.surfaceContainerHighest,
          color: budgetColor(context, status),
        ),
      ),
    );
  }
}
