import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/widgets/common.dart';
import 'lock_service.dart';
import 'pin_pad.dart';

/// Pengaturan kunci aplikasi (F27): PIN 6 digit, sidik jari, dan jeda kunci otomatis.
class SecurityPage extends ConsumerStatefulWidget {
  const SecurityPage({super.key});

  @override
  ConsumerState<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends ConsumerState<SecurityPage> {
  bool? _bioAvailable;

  @override
  void initState() {
    super.initState();
    ref.read(biometricProvider).canUse().then((v) {
      if (mounted) setState(() => _bioAvailable = v);
    });
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Pasang PIN baru: ketik lalu ulangi.
  Future<bool> _createPin() async {
    final pin = await Navigator.of(context)
        .push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PinCreatePage()));
    if (pin == null || !mounted) return false;
    await ref.read(lockProvider.notifier).setPin(pin);
    return true;
  }

  /// Meminta PIN lama sebelum mengubah/mematikan kunci.
  Future<bool> _verify(String title) async {
    final ok = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => PinVerifyPage(title: title)));
    return ok == true;
  }

  Future<void> _toggleLock(bool on) async {
    if (on) {
      if (await _createPin()) _snack('Kunci aplikasi aktif. PIN diminta saat Ledgr dibuka.');
    } else if (await _verify('Masukkan PIN untuk mematikan kunci')) {
      await ref.read(lockProvider.notifier).disable();
      _snack('Kunci aplikasi dimatikan');
    }
  }

  Future<void> _changePin() async {
    if (!await _verify('Masukkan PIN lama')) return;
    if (await _createPin()) _snack('PIN berhasil diganti');
  }

  Future<void> _toggleBio(bool on) async {
    final ok = await ref.read(lockProvider.notifier).setBiometric(on);
    if (!ok && mounted) _snack('Sidik jari belum bisa dipakai. Pastikan sidik jari sudah terdaftar di HP.');
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(lockProvider);
    final muted = context.ledgr.muted;
    return Scaffold(
      appBar: AppBar(title: const Text('Kunci aplikasi')),
      body: ListView(
        padding: const EdgeInsets.all(Gap.lg),
        children: [
          SurfaceCard(
            child: Row(
              children: [
                Icon(
                  lock.enabled ? Icons.lock_rounded : Icons.lock_open_rounded,
                  size: 36,
                  color: lock.enabled ? context.ledgr.income : muted,
                ),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lock.enabled ? 'Ledgr terkunci dengan PIN' : 'Kunci aplikasi mati',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      Text(
                        'PIN disimpan dalam bentuk hash di penyimpanan aman HP, bukan teks asli.',
                        style: TextStyle(color: muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: Column(
              children: [
                SwitchListTile(
                  key: const Key('lock_switch'),
                  value: lock.enabled,
                  onChanged: _toggleLock,
                  title: const Text('Kunci dengan PIN', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('6 angka, diminta saat membuka Ledgr', style: TextStyle(color: muted)),
                ),
                if (lock.enabled) ...[
                  ListTile(
                    key: const Key('lock_change'),
                    minTileHeight: 56,
                    leading: Icon(Icons.password_rounded, color: context.colors.primary),
                    title: const Text('Ganti PIN', style: TextStyle(fontWeight: FontWeight.w600)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _changePin,
                  ),
                  SwitchListTile(
                    key: const Key('bio_switch'),
                    value: lock.biometric,
                    onChanged: _bioAvailable == true ? _toggleBio : null,
                    secondary: Icon(Icons.fingerprint_rounded, color: context.colors.primary),
                    title: const Text('Buka dengan sidik jari', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      _bioAvailable == false
                          ? 'Tidak tersedia / belum ada sidik jari terdaftar di HP'
                          : 'PIN tetap bisa dipakai',
                      style: TextStyle(color: muted),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (lock.enabled) ...[
            const SizedBox(height: Gap.lg),
            Text('Kunci otomatis', style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: Gap.xs),
            Text('Kunci lagi kalau Ledgr ditinggal ke aplikasi lain selama:', style: TextStyle(color: muted)),
            const SizedBox(height: Gap.sm),
            Wrap(
              spacing: Gap.sm,
              children: [
                for (final s in LockNotifier.delays)
                  ChoiceChip(
                    key: Key('delay_$s'),
                    label: Text(delayLabel(s)),
                    selected: lock.delaySeconds == s,
                    onSelected: (_) => ref.read(lockProvider.notifier).setDelay(s),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String delayLabel(int s) => switch (s) {
  0 => 'Langsung',
  < 60 => '$s detik',
  _ => '${s ~/ 60} menit',
};

/// Layar membuat PIN baru (dua langkah: ketik, lalu ulangi).
class PinCreatePage extends StatefulWidget {
  const PinCreatePage({super.key});

  @override
  State<PinCreatePage> createState() => _PinCreatePageState();
}

class _PinCreatePageState extends State<PinCreatePage> {
  String? _first;
  String? _error;

  Future<bool> _onPin(String pin) async {
    if (_first == null) {
      final err = PinRules.validateNew(pin);
      setState(() => _error = err);
      if (err != null) return false;
      setState(() => _first = pin);
      return true;
    }
    if (pin != _first) {
      setState(() {
        _first = null;
        _error = 'PIN tidak sama. Ulangi dari awal.';
      });
      return false;
    }
    Navigator.of(context).pop(pin);
    return true;
  }

  @override
  Widget build(BuildContext context) => _PinScaffold(
    title: _first == null ? 'Buat PIN baru' : 'Ulangi PIN',
    subtitle: _first == null
        ? 'Pilih 6 angka yang mudah kamu ingat, tapi susah ditebak.'
        : 'Ketik sekali lagi PIN yang sama.',
    error: _error,
    // Key berbeda per langkah supaya titik PIN kosong lagi.
    pad: PinPad(key: ValueKey(_first == null), onCompleted: _onPin),
  );
}

/// Layar konfirmasi PIN lama. Mengembalikan true kalau benar.
class PinVerifyPage extends ConsumerStatefulWidget {
  const PinVerifyPage({super.key, required this.title});
  final String title;

  @override
  ConsumerState<PinVerifyPage> createState() => _PinVerifyPageState();
}

class _PinVerifyPageState extends ConsumerState<PinVerifyPage> {
  String? _error;

  Future<bool> _onPin(String pin) async {
    final r = ref.read(lockProvider.notifier).check(pin);
    if (r == PinResult.ok) {
      Navigator.of(context).pop(true);
      return true;
    }
    setState(
      () => _error = r == PinResult.lockedOut
          ? 'Terlalu banyak salah. Tunggu ${PinRules.lockout.inSeconds} detik.'
          : 'PIN salah. Sisa ${PinRules.maxAttempts - ref.read(lockProvider).failed} percobaan.',
    );
    return false;
  }

  @override
  Widget build(BuildContext context) => _PinScaffold(
    title: widget.title,
    subtitle: 'Demi keamanan, konfirmasi dulu PIN yang sekarang.',
    error: _error,
    pad: PinPad(onCompleted: _onPin),
  );
}

class _PinScaffold extends StatelessWidget {
  const _PinScaffold({required this.title, required this.subtitle, required this.pad, this.error});
  final String title;
  final String subtitle;
  final String? error;
  final Widget pad;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
        child: Column(
          children: [
            Text(
              title,
              key: const Key('pin_title'),
              style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: Gap.xs),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.ledgr.muted),
            ),
            SizedBox(
              height: 48,
              child: Center(
                child: error == null
                    ? null
                    : Text(
                        error!,
                        key: const Key('pin_error'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.ledgr.expense, fontWeight: FontWeight.w600),
                      ),
              ),
            ),
            pad,
          ],
        ),
      ),
    ),
  );
}
