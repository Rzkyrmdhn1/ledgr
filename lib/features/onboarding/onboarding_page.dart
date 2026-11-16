import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';

/// Onboarding 3 layar (F33). Ilustrasi dibuat dari ikon + gradien (tanpa aset gambar).
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _Slide {
  const _Slide(this.icon, this.title, this.body);
  final IconData icon;
  final String title;
  final String body;
}

const _slides = [
  _Slide(
    Icons.bolt_rounded,
    'Catat dalam hitungan detik',
    'Keypad khusus Rupiah dan kategori sekali ketuk. Jajan kopi? Tiga ketukan, beres.',
  ),
  _Slide(
    Icons.donut_large_rounded,
    'Lihat uangmu lari ke mana',
    'Grafik yang clean, anggaran per kategori, dan insight biar nggak boncos di tengah bulan.',
  ),
  _Slide(
    Icons.storefront_rounded,
    'Pribadi atau usaha, bisa',
    'Pisahkan uang jajan dan uang dagangan. Laporan laba rugi sederhana untuk UMKM juga ada.',
  ),
];

class _OnboardingPageState extends State<OnboardingPage> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _slides.length - 1) {
      context.go(Routes.setup);
    } else {
      _controller.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    final last = _index == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('onboarding_skip'),
                style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
                onPressed: () => context.go(Routes.setup),
                child: const Text('Lewati'),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final s = _slides[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.xxl),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 200,
                          height: 200,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: context.ledgr.cardGradient,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: primary.withValues(alpha: 0.3),
                                blurRadius: 48,
                                offset: const Offset(0, 16),
                              ),
                            ],
                          ),
                          child: Icon(s.icon, size: 96, color: Colors.white),
                        ),
                        const SizedBox(height: 48),
                        Text(s.title, textAlign: TextAlign.center, style: context.text.headlineSmall),
                        const SizedBox(height: Gap.md),
                        Text(
                          s.body,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.ledgr.muted, fontSize: 15, height: 1.5),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _slides.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _index ? 28 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _index ? primary : context.colors.outline,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(Gap.xl),
              child: FilledButton(
                key: const Key('onboarding_next'),
                onPressed: _next,
                child: Text(last ? 'Mulai sekarang' : 'Lanjut'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
