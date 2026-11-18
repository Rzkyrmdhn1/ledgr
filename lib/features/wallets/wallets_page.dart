import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../data/finance_calc.dart';
import '../../data/models.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';
import '../manage/editors.dart';

/// Daftar kantong (F10, F11, F50). Ketuk kartu untuk mengubah/menghapus.
class WalletsPage extends ConsumerWidget {
  const WalletsPage({super.key});

  static String typeLabel(WalletType t) => switch (t) {
    WalletType.cash => 'Tunai',
    WalletType.bank => 'Bank',
    WalletType.ewallet => 'E-wallet',
    WalletType.other => 'Lainnya',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider);
    final total = FinanceCalc.totalBalance(ledger);
    return Scaffold(
      appBar: AppBar(title: const Text('Kantong')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('fab_wallet'),
        onPressed: () => showWalletEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Kantong'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, 96),
        children: [
          Text('Total kekayaan', style: TextStyle(color: context.ledgr.muted)),
          AmountText(
            total,
            key: const Key('wallets_total'),
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: Gap.lg),
          for (final w in ledger.wallets) ...[
            GestureDetector(
              onTap: () => showWalletEditor(context, wallet: w),
              child: _WalletCard(wallet: w, balance: FinanceCalc.walletBalance(ledger, w.id)),
            ),
            const SizedBox(height: Gap.md),
          ],
        ],
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({required this.wallet, required this.balance});
  final Wallet wallet;
  final int balance;

  @override
  Widget build(BuildContext context) {
    final color = Color(wallet.color);
    final hsl = HSLColor.fromColor(color);
    final darker = hsl.withLightness((hsl.lightness - 0.18).clamp(0, 1)).toColor();
    return Container(
      key: Key('wallet_card_${wallet.id}'),
      height: 132,
      padding: const EdgeInsets.all(Gap.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.lg),
        gradient: LinearGradient(colors: [color, darker], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(iconFor(wallet.iconKey), color: Colors.white),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Text(
                  wallet.name,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Text(
                  WalletsPage.typeLabel(wallet.type),
                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const Spacer(),
          Text('Saldo', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5)),
          AmountText(
            balance,
            color: Colors.white,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}
