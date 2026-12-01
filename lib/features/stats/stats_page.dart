import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../core/utils/currency.dart';
import '../../core/utils/date_fmt.dart';
import '../../data/finance_calc.dart';
import '../../data/models.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';
import '../report/export_sheet.dart';

enum StatsPeriod { week, month, year }

/// Statistik / laporan (F21-F24, F44, F49).
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  StatsPeriod _period = StatsPeriod.month;
  TxnType _donutType = TxnType.expense;
  int _touched = -1;

  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(ledgerProvider);
    final today = ref.watch(clockProvider)();
    final business = ledger.book.isBusiness;
    final c = context.ledgr;

    // Rentang periode yang dipilih.
    final (DateTime start, DateTime end, String periodLabel) = switch (_period) {
      StatsPeriod.week => (
        dateOnly(today).subtract(const Duration(days: 6)),
        dateOnly(today).add(const Duration(days: 1)),
        '7 hari terakhir',
      ),
      StatsPeriod.month => (FinanceCalc.monthStart(today), FinanceCalc.nextMonthStart(today), formatMonthYear(today)),
      StatsPeriod.year => (DateTime(today.year), DateTime(today.year + 1), 'Tahun ${today.year}'),
    };
    final txns = FinanceCalc.inRange(ledger.txns, start, end).toList();
    final income = FinanceCalc.sumOf(txns, TxnType.income);
    final expense = FinanceCalc.sumOf(txns, TxnType.expense);
    final totals = FinanceCalc.totalsByCategory(ledger, txns, _donutType);
    final donutTotal = totals.fold(0, (s, t) => s + t.amount);
    final flow = switch (_period) {
      StatsPeriod.week => FinanceCalc.dailyFlow(ledger.txns, today, 7),
      StatsPeriod.month => FinanceCalc.weeklyFlowInMonth(ledger.txns, today),
      StatsPeriod.year => FinanceCalc.monthlyFlowInYear(ledger.txns, today.year),
    };
    final change = FinanceCalc.biggestIncrease(ledger, today);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistik'),
        actions: [
          IconButton(
            key: const Key('export_pdf'),
            tooltip: 'Ekspor PDF',
            icon: const Icon(Icons.picture_as_pdf_rounded),
            onPressed: () => showExportSheet(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, 120),
        children: [
          SegmentedButton<StatsPeriod>(
            key: const Key('period_selector'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: StatsPeriod.week, label: Text('Minggu')),
              ButtonSegment(value: StatsPeriod.month, label: Text('Bulan')),
              ButtonSegment(value: StatsPeriod.year, label: Text('Tahun')),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() {
              _period = s.first;
              _touched = -1;
            }),
            style: SegmentedButton.styleFrom(minimumSize: const Size(0, 48)),
          ),
          const SizedBox(height: Gap.sm),
          Text(
            periodLabel,
            key: const Key('period_label'),
            style: TextStyle(color: c.muted),
          ),
          const SizedBox(height: Gap.md),
          // Ringkasan masuk/keluar/selisih
          Row(
            children: [
              Expanded(
                child: _SummaryTile(label: business ? 'Pendapatan' : 'Masuk', amount: income, color: c.income),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: _SummaryTile(label: business ? 'Biaya' : 'Keluar', amount: expense, color: c.expense),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: _SummaryTile(
                  label: 'Selisih',
                  amount: income - expense,
                  color: income - expense >= 0 ? c.income : c.expense,
                ),
              ),
            ],
          ),
          if (business) ...[const SizedBox(height: Gap.lg), _ProfitLossCard(pl: FinanceCalc.profitLoss(ledger, txns))],
          // ---------- Donat per kategori (F21) ----------
          const SizedBox(height: Gap.lg),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Per kategori', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                    SegmentedButton<TxnType>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: TxnType.expense, label: Text('Keluar')),
                        ButtonSegment(value: TxnType.income, label: Text('Masuk')),
                      ],
                      selected: {_donutType},
                      onSelectionChanged: (s) => setState(() {
                        _donutType = s.first;
                        _touched = -1;
                      }),
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        minimumSize: const Size(0, 40),
                        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.lg),
                if (totals.isEmpty)
                  const EmptyState(
                    icon: Icons.donut_large_rounded,
                    title: 'Belum ada data',
                    message: 'Grafik muncul setelah ada transaksi di periode ini.',
                  )
                else ...[
                  SizedBox(
                    height: 220,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        PieChart(
                          key: const Key('donut_chart'),
                          PieChartData(
                            sectionsSpace: 3,
                            centerSpaceRadius: 68,
                            startDegreeOffset: -90,
                            pieTouchData: PieTouchData(
                              touchCallback: (event, response) {
                                if (!event.isInterestedForInteractions || response?.touchedSection == null) {
                                  return;
                                }
                                setState(() => _touched = response!.touchedSection!.touchedSectionIndex);
                              },
                            ),
                            sections: [
                              for (final (i, t) in totals.indexed)
                                PieChartSectionData(
                                  value: t.amount.toDouble(),
                                  color: Color(t.category.color),
                                  radius: i == _touched ? 34 : 26,
                                  showTitle: false,
                                ),
                            ],
                          ),
                          duration: const Duration(milliseconds: 400),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _touched >= 0 && _touched < totals.length ? totals[_touched].category.name : 'Total',
                              style: TextStyle(color: c.muted, fontSize: 12.5),
                            ),
                            SizedBox(
                              width: 120,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: AmountText(
                                  _touched >= 0 && _touched < totals.length ? totals[_touched].amount : donutTotal,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                                ),
                              ),
                            ),
                            if (_touched >= 0 && _touched < totals.length)
                              Text(
                                '${(totals[_touched].share * 100).toStringAsFixed(1)}%',
                                style: TextStyle(color: c.muted, fontSize: 12.5),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Gap.lg),
                  for (final (i, t) in totals.indexed)
                    InkWell(
                      borderRadius: BorderRadius.circular(Radii.sm),
                      onTap: () => setState(() => _touched = _touched == i ? -1 : i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            IconBubble(icon: iconFor(t.category.iconKey), color: Color(t.category.color), size: 36),
                            const SizedBox(width: Gap.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t.category.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 4),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(Radii.pill),
                                    child: LinearProgressIndicator(
                                      value: t.share,
                                      minHeight: 6,
                                      color: Color(t.category.color),
                                      backgroundColor: context.colors.surfaceContainerHighest,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: Gap.md),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                AmountText(
                                  t.amount,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                ),
                                Text('${(t.share * 100).round()}%', style: TextStyle(color: c.muted, fontSize: 12)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          // ---------- Perbandingan bulan lalu (F24) ----------
          if (change != null && _period == StatsPeriod.month) ...[
            const SizedBox(height: Gap.lg),
            Container(
              key: const Key('compare_card'),
              padding: const EdgeInsets.all(Gap.lg),
              decoration: BoxDecoration(
                color: c.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(Radii.lg),
              ),
              child: Row(
                children: [
                  Icon(Icons.trending_up_rounded, color: c.warning),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      'Pengeluaran ${change.category.name.toLowerCase()} naik ${(change.percent * 100).round()}% '
                      'dibanding periode yang sama bulan lalu.',
                      style: const TextStyle(height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
          // ---------- Arus kas (F22) ----------
          const SizedBox(height: Gap.lg),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Arus kas', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: Gap.xs),
                Row(
                  children: [
                    _Legend(color: c.income, label: business ? 'Pendapatan' : 'Masuk'),
                    const SizedBox(width: Gap.lg),
                    _Legend(color: c.expense, label: business ? 'Biaya' : 'Keluar'),
                  ],
                ),
                const SizedBox(height: Gap.lg),
                SizedBox(
                  height: 220,
                  child: _FlowChart(
                    key: ValueKey('flow_${_period.name}'),
                    flow: flow,
                    incomeLabel: business ? 'Pendapatan' : 'Masuk',
                    expenseLabel: business ? 'Biaya' : 'Keluar',
                  ),
                ),
              ],
            ),
          ),
          // ---------- Heatmap (F44) ----------
          const SizedBox(height: Gap.lg),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Kalender boros', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 2),
                Text(
                  'Makin pekat = makin banyak keluar · ${formatMonthYear(today)}',
                  style: TextStyle(color: c.muted, fontSize: 12.5),
                ),
                const SizedBox(height: Gap.md),
                _Heatmap(levels: FinanceCalc.heatmapLevels(ledger.txns, today), month: today),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.label, required this.amount, required this.color});
  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(Gap.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: context.ledgr.muted, fontSize: 12)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AmountText(
              amount,
              color: color,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfitLossCard extends StatelessWidget {
  const _ProfitLossCard({required this.pl});
  final ProfitLoss pl;

  @override
  Widget build(BuildContext context) {
    final c = context.ledgr;
    Widget row(String label, int v, {bool bold = false, Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
          ),
          AmountText(
            v,
            color: color,
            style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600),
          ),
        ],
      ),
    );
    return SurfaceCard(
      key: const Key('profit_loss'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Laba rugi sederhana', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: Gap.sm),
          row('Pendapatan', pl.revenue),
          row('Harga pokok (bahan baku)', -pl.cogs),
          const Divider(height: Gap.lg),
          row('Laba kotor', pl.grossProfit, bold: true),
          row('Biaya operasional', -pl.operating),
          const Divider(height: Gap.lg),
          row(
            pl.netProfit >= 0 ? 'Laba bersih' : 'Rugi bersih',
            pl.netProfit,
            bold: true,
            color: pl.netProfit >= 0 ? c.income : c.expense,
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: context.ledgr.muted, fontSize: 12.5)),
      ],
    );
  }
}

/// Grafik batang masuk vs keluar per periode (masukan uji coba #7).
///
/// - Sumbu kiri memakai [niceAxis]: angka bulat tanpa koma (200 rb, 400 rb, 1 jt).
/// - Label bawah dua baris: "M1" + "1-7 Nov" (bulan), "Sen" + "16" (minggu).
/// - Batang tumbuh dari bawah saat grafik muncul / periode diganti, dan
///   bisa diketuk untuk melihat tanggal dan nominal persisnya.
class _FlowChart extends StatelessWidget {
  const _FlowChart({super.key, required this.flow, required this.incomeLabel, required this.expenseLabel});
  final List<FlowBucket> flow;
  final String incomeLabel;
  final String expenseLabel;

  static const growDuration = Duration(milliseconds: 750);

  @override
  Widget build(BuildContext context) {
    final c = context.ledgr;
    final maxV = flow.fold<int>(0, (m, b) => [m, b.income, b.expense].reduce((a, b) => a > b ? a : b));
    final (top, step) = niceAxis(maxV);
    final hasSub = flow.any((b) => b.sublabel.isNotEmpty);
    final barWidth = flow.length > 7 ? 7.0 : 12.0;

    BarChartRodData rod(double y, Color color) => BarChartRodData(
      toY: y,
      width: barWidth,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
      gradient: LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [color.withValues(alpha: 0.55), color],
      ),
    );

    // TweenAnimationBuilder: nilai t naik 0 -> 1, tinggi batang = nilai asli × t.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: growDuration,
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => BarChart(
        key: const Key('flow_chart'),
        BarChartData(
          maxY: top.toDouble(),
          minY: 0,
          alignment: BarChartAlignment.spaceAround,
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: step.toDouble(),
            getDrawingHorizontalLine: (_) => FlLine(color: context.colors.outline, strokeWidth: 0.6, dashArray: [4, 4]),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 50,
                interval: step.toDouble(),
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(formatAxis(v.round()), style: TextStyle(fontSize: 10, color: c.muted)),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: hasSub ? 38 : 24,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (i < 0 || i >= flow.length) return const SizedBox.shrink();
                  final b = flow[i];
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          b.label,
                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: c.muted),
                        ),
                        if (b.sublabel.isNotEmpty) Text(b.sublabel, style: TextStyle(fontSize: 9, color: c.muted)),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => context.colors.inverseSurface,
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItem: (group, gi, r, ri) {
                final b = flow[group.x];
                final when = [b.label, if (b.sublabel.isNotEmpty) b.sublabel].join(' · ');
                final amount = ri == 0 ? b.income : b.expense;
                return BarTooltipItem(
                  '$when\n',
                  TextStyle(color: context.colors.onInverseSurface, fontSize: 11),
                  children: [
                    TextSpan(
                      text: '${ri == 0 ? incomeLabel : expenseLabel} ${formatRupiah(amount)}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ],
                );
              },
            ),
          ),
          barGroups: [
            for (final (i, b) in flow.indexed)
              BarChartGroupData(
                x: i,
                barsSpace: 3,
                barRods: [rod(b.income * t, c.income), rod(b.expense * t, c.expense)],
              ),
          ],
        ),
        duration: Duration.zero,
      ),
    );
  }
}

/// Kalender heatmap bulan berjalan (Senin di kolom pertama).
class _Heatmap extends StatelessWidget {
  const _Heatmap({required this.levels, required this.month});
  final List<int> levels;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final base = context.ledgr.expense;
    final offset = DateTime(month.year, month.month).weekday - 1; // kolom kosong sebelum tanggal 1
    final cells = offset + levels.length;
    final rows = (cells / 7).ceil();
    Color colorFor(int level) =>
        level == 0 ? context.colors.surfaceContainerHighest : base.withValues(alpha: 0.2 + level * 0.2);

    return Column(
      children: [
        Row(
          children: [
            for (final d in kWeekdayShort)
              Expanded(
                child: Center(
                  child: Text(d, style: TextStyle(fontSize: 11, color: context.ledgr.muted)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var r = 0; r < rows; r++)
          Row(
            children: [
              for (var col = 0; col < 7; col++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final idx = r * 7 + col - offset;
                      if (idx < 0 || idx >= levels.length) return const SizedBox(height: 36);
                      return Padding(
                        padding: const EdgeInsets.all(2.5),
                        child: Container(
                          height: 31,
                          decoration: BoxDecoration(
                            color: colorFor(levels[idx]),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${idx + 1}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: levels[idx] >= 3 ? Colors.white : context.ledgr.muted,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
