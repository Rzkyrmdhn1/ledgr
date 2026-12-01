import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../core/utils/currency.dart';
import '../../core/utils/date_fmt.dart';
import '../../data/finance_calc.dart';
import '../../data/models.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';
import '../budget/budget_page.dart';

/// Beranda / dashboard (F20): saldo total, ringkasan bulan ini, kantong,
/// insight, anggaran, dan transaksi terakhir.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider);
    final today = ref.watch(clockProvider)();
    final hidden = ref.watch(settingsProvider.select((s) => s.hideAmounts));
    final monthTxns = FinanceCalc.inMonth(ledger.txns, today).toList();
    final income = FinanceCalc.sumOf(monthTxns, TxnType.income);
    final expense = FinanceCalc.sumOf(monthTxns, TxnType.expense);
    final recent = ledger.txns.take(5).toList();
    final budgets = FinanceCalc.budgetUsages(ledger, today)..sort((a, b) => b.ratio.compareTo(a.ratio));
    final business = ledger.book.isBusiness;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          key: const Key('home_list'),
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            // ---------- Header ----------
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.sm, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${greeting(today)},', style: TextStyle(color: context.ledgr.muted)),
                        Text(
                          '${ledger.book.ownerName} 👋',
                          key: const Key('home_owner'),
                          style: context.text.headlineSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('toggle_hide'),
                    tooltip: hidden ? 'Tampilkan nominal' : 'Sembunyikan nominal',
                    onPressed: () => ref.read(settingsProvider.notifier).toggleHideAmounts(),
                    icon: Icon(hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                  ),
                  IconButton(
                    key: const Key('home_notif'),
                    tooltip: 'Pengingat & notifikasi',
                    onPressed: () => context.push(Routes.reminders),
                    icon: const Icon(Icons.notifications_none_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _BookChip(name: ledger.book.name, mode: ledger.book.mode),
              ),
            ),
            // ---------- Kartu saldo ----------
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.lg, 0),
              child: _BalanceCard(
                total: FinanceCalc.totalBalance(ledger),
                income: income,
                expense: expense,
                month: today,
                business: business,
              ),
            ),
            // ---------- Aksi cepat ----------
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.lg, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _QuickAction(
                    key: const Key('qa_expense'),
                    icon: Icons.north_east_rounded,
                    label: business ? 'Biaya' : 'Keluar',
                    color: context.ledgr.expense,
                    onTap: () => context.push(Routes.addWith(type: TxnType.expense)),
                  ),
                  _QuickAction(
                    key: const Key('qa_income'),
                    icon: Icons.south_west_rounded,
                    label: business ? 'Pendapatan' : 'Masuk',
                    color: context.ledgr.income,
                    onTap: () => context.push(Routes.addWith(type: TxnType.income)),
                  ),
                  _QuickAction(
                    key: const Key('qa_transfer'),
                    icon: Icons.swap_horiz_rounded,
                    label: 'Transfer',
                    color: context.ledgr.transfer,
                    onTap: () => context.push(Routes.addWith(type: TxnType.transfer)),
                  ),
                  _QuickAction(
                    icon: Icons.savings_rounded,
                    label: 'Tabungan',
                    color: context.ledgr.warning,
                    onTap: () => context.push(Routes.goals),
                  ),
                ],
              ),
            ),
            // ---------- Kantong (F10, F50) ----------
            SectionHeader('Kantong', action: 'Kelola', onAction: () => context.push(Routes.wallets)),
            SizedBox(
              height: 112,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                scrollDirection: Axis.horizontal,
                itemCount: ledger.wallets.length,
                separatorBuilder: (_, _) => const SizedBox(width: Gap.md),
                itemBuilder: (context, i) {
                  final w = ledger.wallets[i];
                  return _PocketCard(wallet: w, balance: FinanceCalc.walletBalance(ledger, w.id));
                },
              ),
            ),
            // ---------- Insight (F43) / laba rugi (F49) ----------
            if (ledger.txns.isNotEmpty) ...[
              const SizedBox(height: Gap.lg),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                child: business
                    ? _ProfitCard(pl: FinanceCalc.profitLoss(ledger, monthTxns))
                    : _InsightCard(insight: FinanceCalc.insight(ledger, today), hidden: hidden),
              ),
            ],
            // ---------- Anggaran (F16) ----------
            if (budgets.isNotEmpty) ...[
              SectionHeader('Anggaran bulan ini', action: 'Semua', onAction: () => context.push(Routes.budget)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                child: SurfaceCard(
                  onTap: () => context.push(Routes.budget),
                  child: Column(
                    children: [
                      for (final (i, b) in budgets.take(2).indexed) ...[
                        if (i > 0) const SizedBox(height: Gap.lg),
                        BudgetProgressRow(usage: b, compact: true),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            // ---------- Transaksi terakhir (F05) ----------
            SectionHeader(
              'Transaksi terakhir',
              action: recent.isEmpty ? null : 'Lihat semua',
              onAction: () => context.go(Routes.history),
            ),
            if (recent.isEmpty)
              EmptyState(
                key: const Key('home_empty'),
                icon: Icons.receipt_long_rounded,
                title: 'Belum ada catatan',
                message: 'Catatan pertamamu tinggal satu ketukan lagi.',
                actionLabel: 'Catat sekarang',
                onAction: () => context.push(Routes.add),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
                child: Column(children: [for (final t in recent) TxnTile(txn: t, showDate: true)]),
              ),
          ],
        ),
      ),
    );
  }
}

class _BookChip extends StatelessWidget {
  const _BookChip({required this.name, required this.mode});
  final String name;
  final BookMode mode;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: context.colors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            mode == BookMode.business ? Icons.storefront_rounded : Icons.person_rounded,
            size: 16,
            color: context.colors.primary,
          ),
          const SizedBox(width: 6),
          Text(
            '$name · ${modeLabel(mode)}',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: context.colors.primary),
          ),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.total,
    required this.income,
    required this.expense,
    required this.month,
    required this.business,
  });

  final int total;
  final int income;
  final int expense;
  final DateTime month;
  final bool business;

  @override
  Widget build(BuildContext context) {
    final g = context.ledgr.cardGradient;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.lg),
        boxShadow: [BoxShadow(color: g.first.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 12))],
      ),
      // Gradien + lingkaran dekoratif dipotong mengikuti sudut kartu.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.lg),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -40,
                top: -50,
                child: Container(
                  width: 160,
                  height: 160,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
                ),
              ),
              Positioned(
                left: -30,
                bottom: -60,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.05)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(Gap.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total saldo', style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
                    const SizedBox(height: Gap.xs),
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: total.toDouble()),
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) => AmountText(
                        v.round(),
                        key: const Key('home_total'),
                        color: Colors.white,
                        style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                      ),
                    ),
                    const SizedBox(height: Gap.lg),
                    Row(
                      children: [
                        Expanded(
                          child: _MiniStat(
                            label: business
                                ? 'Pendapatan ${kMonthShort[month.month - 1]}'
                                : 'Masuk ${kMonthShort[month.month - 1]}',
                            amount: income,
                            icon: Icons.south_west_rounded,
                          ),
                        ),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: _MiniStat(
                            label: business
                                ? 'Biaya ${kMonthShort[month.month - 1]}'
                                : 'Keluar ${kMonthShort[month.month - 1]}',
                            amount: expense,
                            icon: Icons.north_east_rounded,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.amount, required this.icon});
  final String label;
  final int amount;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5)),
                AmountText(
                  amount,
                  color: Colors.white,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({super.key, required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.md),
      child: SizedBox(
        width: 76,
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18)),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// Kartu "kantong" ala dompet digital (F50).
class _PocketCard extends StatelessWidget {
  const _PocketCard({required this.wallet, required this.balance});
  final Wallet wallet;
  final int balance;

  @override
  Widget build(BuildContext context) {
    final color = Color(wallet.color);
    return Container(
      width: 168,
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: context.ledgr.card,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBubble(icon: iconFor(wallet.iconKey), color: color, size: 36),
          const Spacer(),
          Text(
            wallet.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: context.ledgr.muted, fontSize: 12.5),
          ),
          AmountText(balance, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ],
      ),
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.insight, required this.hidden});
  final Insight insight;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final warn = insight.runOutDay != null;
    final color = warn ? context.ledgr.warning : context.ledgr.income;
    final avg = hidden ? kHiddenAmount : formatRupiah(insight.avgDaily);
    final message = warn
        ? 'Rata-rata pengeluaranmu $avg per hari. Kalau begini terus, saldo habis sekitar tanggal ${insight.runOutDay}.'
        : 'Rata-rata pengeluaranmu $avg per hari. Aman, saldo cukup sampai akhir bulan.';
    return Container(
      key: const Key('insight_card'),
      padding: const EdgeInsets.all(Gap.lg),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(Radii.lg)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(warn ? Icons.tips_and_updates_rounded : Icons.verified_rounded, color: color),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  warn ? 'Insight: rem dikit, ya' : 'Insight: kondisi aman',
                  style: TextStyle(fontWeight: FontWeight.w800, color: color),
                ),
                const SizedBox(height: 4),
                Text(message, style: const TextStyle(height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfitCard extends StatelessWidget {
  const _ProfitCard({required this.pl});
  final ProfitLoss pl;

  @override
  Widget build(BuildContext context) {
    final positive = pl.netProfit >= 0;
    final color = positive ? context.ledgr.income : context.ledgr.expense;
    return SurfaceCard(
      key: const Key('profit_card'),
      child: Row(
        children: [
          IconBubble(icon: positive ? Icons.trending_up_rounded : Icons.trending_down_rounded, color: color),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  positive ? 'Laba bersih bulan ini' : 'Rugi bulan ini',
                  style: TextStyle(color: context.ledgr.muted),
                ),
                AmountText(
                  pl.netProfit,
                  color: color,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
