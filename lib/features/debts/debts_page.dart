import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_fmt.dart';
import '../../data/models.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';
import '../manage/editors.dart';

/// Utang-piutang (F19). Bisa ditandai lunas (perubahan masih di memori).
class DebtsPage extends ConsumerWidget {
  const DebtsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final debts = ref.watch(ledgerProvider).debts;
    final today = ref.watch(clockProvider)();

    Widget list(bool owedToMe) {
      final items = debts.where((d) => d.owedToMe == owedToMe).toList()
        ..sort((a, b) => (a.paid ? 1 : 0).compareTo(b.paid ? 1 : 0));
      final open = items.where((d) => !d.paid).fold(0, (s, d) => s + d.amount);
      if (items.isEmpty) {
        return Center(
          child: EmptyState(
            icon: Icons.handshake_rounded,
            title: owedToMe ? 'Tidak ada piutang' : 'Bebas utang',
            message: owedToMe ? 'Belum ada yang berutang padamu.' : 'Mantap, tidak ada utang yang tercatat.',
          ),
        );
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.lg, 96),
        children: [
          Text(owedToMe ? 'Belum dibayar ke kamu' : 'Belum kamu bayar', style: TextStyle(color: context.ledgr.muted)),
          AmountText(
            open,
            color: owedToMe ? context.ledgr.income : context.ledgr.expense,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: Gap.lg),
          for (final d in items) ...[
            _DebtTile(
              debt: d,
              today: today,
              onToggle: () {
                HapticFeedback.lightImpact();
                ref.read(ledgerProvider.notifier).toggleDebtPaid(d.id);
              },
            ),
            const SizedBox(height: Gap.md),
          ],
        ],
      );
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Utang & piutang'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Utang saya'),
              Tab(text: 'Piutang'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          key: const Key('fab_debt'),
          onPressed: () => showDebtEditor(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Catatan'),
        ),
        body: TabBarView(children: [list(false), list(true)]),
      ),
    );
  }
}

class _DebtTile extends StatelessWidget {
  const _DebtTile({required this.debt, required this.today, required this.onToggle});
  final Debt debt;
  final DateTime today;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.ledgr;
    final due = debt.dueDate;
    final daysLeft = due == null ? null : dateOnly(due).difference(dateOnly(today)).inDays;
    final dueText = debt.paid
        ? 'Lunas'
        : due == null
        ? 'Tanpa jatuh tempo'
        : daysLeft! < 0
        ? 'Lewat ${-daysLeft} hari'
        : daysLeft == 0
        ? 'Jatuh tempo hari ini'
        : 'Jatuh tempo ${formatDate(due)} ($daysLeft hari lagi)';
    return Opacity(
      opacity: debt.paid ? 0.55 : 1,
      child: SurfaceCard(
        key: Key('debt_card_${debt.id}'),
        onTap: () => showDebtEditor(context, debt: debt),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: context.colors.primary.withValues(alpha: 0.15),
              child: Text(
                debt.person.characters.first.toUpperCase(),
                style: TextStyle(fontWeight: FontWeight.w800, color: context.colors.primary),
              ),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(debt.person, style: const TextStyle(fontWeight: FontWeight.w700)),
                  AmountText(debt.amount, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                    dueText,
                    style: TextStyle(
                      fontSize: 12,
                      color: daysLeft != null && daysLeft < 0 && !debt.paid ? c.expense : c.muted,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: Key('debt_toggle_${debt.id}'),
              tooltip: debt.paid ? 'Tandai belum lunas' : 'Tandai lunas',
              onPressed: onToggle,
              icon: Icon(
                debt.paid ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: debt.paid ? c.income : c.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
