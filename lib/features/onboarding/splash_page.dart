import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';

/// Layar pembuka: logo muncul dengan animasi lalu pindah ke onboarding/beranda.
class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  static const duration = Duration(milliseconds: 1400);

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))
    ..forward();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(SplashPage.duration, () {
      if (!mounted) return;
      final onboarded = ref.read(settingsProvider).onboarded;
      context.go(onboarded ? Routes.home : Routes.onboarding);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: _anim, curve: Curves.easeOutBack);
    return Scaffold(
      body: Center(
        child: FadeTransition(
          opacity: _anim,
          child: ScaleTransition(
            scale: Tween(begin: 0.8, end: 1.0).animate(curved),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const LedgrLogo(size: 96),
                const SizedBox(height: Gap.lg),
                Text('Ledgr', style: context.text.headlineMedium),
                const SizedBox(height: Gap.xs),
                Text('Melek duit, mulai hari ini', style: TextStyle(color: context.ledgr.muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
