import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/common.dart';
import '../../state/sync.dart';
import 'lock_service.dart';
import 'pin_pad.dart';

/// Membungkus seluruh aplikasi: menampilkan layar kunci di atas semua halaman
/// saat terkunci, dan mengunci lagi kalau aplikasi ditinggal lebih lama dari
/// jeda yang dipilih (requirement M02).
class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate> {
  late final AppLifecycleListener _lifecycle;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: () => _pausedAt = DateTime.now(),
      onResume: () {
        final at = _pausedAt;
        _pausedAt = null;
        if (at != null) ref.read(lockProvider.notifier).onResumed(DateTime.now().difference(at));
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locked = ref.watch(lockProvider.select((s) => s.locked));
    return Stack(
      children: [
        // Halaman di bawah tidak bisa disentuh/dibaca pembaca layar saat terkunci.
        ExcludeSemantics(
          excluding: locked,
          child: AbsorbPointer(absorbing: locked, child: widget.child),
        ),
        if (locked) const Positioned.fill(child: LockScreen()),
      ],
    );
  }
}

/// Layar "Ledgr terkunci": PIN 6 digit atau sidik jari.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String? _message;
  bool _forgot = false;
  bool _wiping = false;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Kalau sidik jari aktif, langsung tawarkan saat layar kunci muncul.
    if (ref.read(lockProvider).biometric) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _biometric());
    }
    _startTickIfLockedOut();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _startTickIfLockedOut() {
    _tick?.cancel();
    if (ref.read(lockProvider.notifier).lockoutLeft == null) return;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (ref.read(lockProvider.notifier).lockoutLeft == null) {
        _tick?.cancel();
        setState(() => _message = null);
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _biometric() async {
    if (!mounted) return;
    final ok = await ref.read(lockProvider.notifier).unlockWithBiometric();
    if (!ok && mounted) setState(() => _message = 'Sidik jari tidak dikenali. Pakai PIN.');
  }

  Future<bool> _submit(String pin) async {
    final n = ref.read(lockProvider.notifier);
    final r = n.unlockWithPin(pin);
    if (r == PinResult.ok) return true;
    setState(() {
      _message = r == PinResult.wrong
          ? 'PIN salah. Sisa ${PinRules.maxAttempts - ref.read(lockProvider).failed} percobaan.'
          : null;
    });
    if (r == PinResult.lockedOut) _startTickIfLockedOut();
    return false;
  }

  Future<void> _wipe() async {
    setState(() => _wiping = true);
    await ref.read(lockProvider.notifier).disable();
    await ref.read(syncProvider.notifier).forgetLocalData();
    ref.read(routerProvider).go(Routes.onboarding);
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(lockProvider);
    final left = ref.read(lockProvider.notifier).lockoutLeft;
    final muted = context.ledgr.muted;
    final info = left != null ? 'Terlalu banyak salah. Coba lagi dalam ${left.inSeconds + 1} detik.' : _message;

    return Material(
      key: const Key('lock_screen'),
      color: context.colors.surface,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(Gap.lg),
                child: _forgot ? _forgotPanel(context) : _pinPanel(context, lock, left, info, muted),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pinPanel(BuildContext context, AppLockState lock, Duration? left, String? info, Color muted) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const LedgrLogo(size: 64),
      const SizedBox(height: Gap.md),
      Text('Ledgr terkunci', style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: Gap.xs),
      Text('Masukkan PIN 6 digit', style: TextStyle(color: muted)),
      SizedBox(
        height: 44,
        child: Center(
          child: info == null
              ? null
              : Text(
                  info,
                  key: const Key('lock_message'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.ledgr.expense, fontWeight: FontWeight.w600),
                ),
        ),
      ),
      PinPad(enabled: left == null, onCompleted: _submit, onBiometric: lock.biometric ? _biometric : null),
      const SizedBox(height: Gap.sm),
      TextButton(
        key: const Key('lock_forgot'),
        onPressed: () => setState(() => _forgot = true),
        child: const Text('Lupa PIN?'),
      ),
    ],
  );

  Widget _forgotPanel(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Icon(Icons.lock_reset_rounded, size: 56, color: context.ledgr.warning),
      const SizedBox(height: Gap.md),
      Text(
        'Lupa PIN?',
        textAlign: TextAlign.center,
        style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: Gap.sm),
      Text(
        'PIN tidak bisa dipulihkan karena tidak disimpan di mana pun. Kamu bisa menghapus PIN '
        'beserta semua data keuangan di HP ini, lalu mulai lagi. Kalau sebelumnya sudah backup ke '
        'akun, data bisa dipulihkan setelah masuk akun.',
        textAlign: TextAlign.center,
        style: TextStyle(color: context.ledgr.muted),
      ),
      const SizedBox(height: Gap.xl),
      FilledButton(
        key: const Key('lock_wipe'),
        onPressed: _wiping ? null : _wipe,
        style: FilledButton.styleFrom(backgroundColor: context.ledgr.expense, minimumSize: const Size(0, 52)),
        child: Text(_wiping ? 'Menghapus...' : 'Hapus data & PIN di HP ini'),
      ),
      const SizedBox(height: Gap.sm),
      OutlinedButton(
        key: const Key('lock_forgot_cancel'),
        onPressed: _wiping ? null : () => setState(() => _forgot = false),
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
        child: const Text('Batal, aku ingat PIN-nya'),
      ),
    ],
  );
}
