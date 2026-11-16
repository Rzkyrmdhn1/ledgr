import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_theme.dart';
import 'router.dart';

/// Kerangka 4 tab utama: Beranda, Riwayat, (+), Statistik, Profil (F35).
///
/// Juga menangani tombol Back Android (M03):
/// - di tab selain Beranda: kembali ke Beranda;
/// - di Beranda: tekan sekali lagi dalam 2 detik untuk keluar.
class ShellScaffold extends StatefulWidget {
  const ShellScaffold({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  State<ShellScaffold> createState() => _ShellScaffoldState();
}

class _ShellScaffoldState extends State<ShellScaffold> {
  DateTime? _lastBackPress;

  void _onBack() {
    final shell = widget.shell;
    if (shell.currentIndex != 0) {
      shell.goBranch(0);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPress != null && now.difference(_lastBackPress!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackPress = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Tekan sekali lagi untuk keluar'), duration: Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: shell,
        extendBody: true,
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: SizedBox(
          width: 64,
          height: 64,
          child: FloatingActionButton(
            key: const Key('fab_add'),
            tooltip: 'Catat transaksi',
            elevation: 4,
            shape: const CircleBorder(),
            onPressed: () {
              HapticFeedback.lightImpact();
              context.push(Routes.add);
            },
            child: const Icon(Icons.add_rounded, size: 32),
          ),
        ),
        bottomNavigationBar: BottomAppBar(
          shape: const CircularNotchedRectangle(),
          notchMargin: 8,
          // Tinggi menyesuaikan area navigasi sistem (gesture bar) supaya tidak terpotong.
          height: 68 + MediaQuery.viewPaddingOf(context).bottom,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          color: context.colors.surface,
          surfaceTintColor: Colors.transparent,
          child: Row(
            children: [
              _NavItem(icon: Icons.home_rounded, label: 'Beranda', index: 0, shell: shell),
              _NavItem(icon: Icons.receipt_long_rounded, label: 'Riwayat', index: 1, shell: shell),
              const SizedBox(width: 72),
              _NavItem(icon: Icons.donut_large_rounded, label: 'Statistik', index: 2, shell: shell),
              _NavItem(icon: Icons.person_rounded, label: 'Profil', index: 3, shell: shell),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.index, required this.shell});

  final IconData icon;
  final String label;
  final int index;
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    final selected = shell.currentIndex == index;
    final color = selected ? context.colors.primary : context.ledgr.muted;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        label: label,
        child: InkWell(
          key: Key('nav_$index'),
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: () => shell.goBranch(index, initialLocation: index == shell.currentIndex),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedScale(
                    scale: selected ? 1.12 : 1,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(icon, color: color),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
