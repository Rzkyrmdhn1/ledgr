import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../core/utils/date_fmt.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';

/// Target tabungan (F18).
class GoalsPage extends ConsumerWidget {
  const GoalsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(ledgerProvider).goals;
    final c = context.ledgr;
    return Scaffold(
      appBar: AppBar(title: const Text('Target tabungan')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showSoon(context, 'Tambah target', 'minggu 2'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Target'),
      ),
      body: goals.isEmpty
          ? const Center(
              child: EmptyState(
                icon: Icons.savings_rounded,
                title: 'Belum ada target',
                message: 'Mau beli apa? Pasang targetnya, Ledgr bantu pantau progresnya.',
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, 96),
              itemCount: goals.length,
              separatorBuilder: (_, _) => const SizedBox(height: Gap.md),
              itemBuilder: (context, i) {
                final g = goals[i];
                return SurfaceCard(
                  child: Row(
                    children: [
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: g.progress,
                                strokeWidth: 6,
                                strokeCap: StrokeCap.round,
                                backgroundColor: context.colors.surfaceContainerHighest,
                              ),
                            ),
                            Icon(iconFor(g.iconKey), color: context.colors.primary),
                          ],
                        ),
                      ),
                      const SizedBox(width: Gap.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(g.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Flexible(
                                  child: AmountText(g.saved, style: const TextStyle(fontWeight: FontWeight.w700)),
                                ),
                                Text(' / ', style: TextStyle(color: c.muted)),
                                Flexible(
                                  child: AmountText(g.target, style: TextStyle(color: c.muted)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${(g.progress * 100).round()}% tercapai'
                              '${g.deadline != null ? ' · target ${formatDate(g.deadline!)}' : ''}',
                              style: TextStyle(color: c.muted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
