import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';

/// Papan PIN 6 digit: titik penanda + tombol angka besar (≥ 48 dp, M07).
///
/// [onCompleted] dipanggil saat digit ke-6 diketik. Kalau mengembalikan
/// false, titik bergetar, HP bergetar (M05), dan isian dikosongkan.
/// Tidak memakai Tooltip/dialog supaya bisa tampil di atas Navigator (layar kunci).
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.onCompleted, this.length = 6, this.enabled = true, this.onBiometric});

  final Future<bool> Function(String pin) onCompleted;
  final int length;
  final bool enabled;

  /// Kalau diisi, tombol sidik jari muncul di pojok kiri bawah.
  final VoidCallback? onBiometric;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _pin = '';
  bool _checking = false;
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _tap(String digit) async {
    if (!widget.enabled || _checking || _pin.length >= widget.length) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += digit);
    if (_pin.length < widget.length) return;
    _checking = true;
    final ok = await widget.onCompleted(_pin);
    if (!mounted) return;
    _checking = false;
    if (!ok) {
      HapticFeedback.heavyImpact();
      _shake.forward(from: 0);
    }
    setState(() => _pin = '');
  }

  void _backspace() {
    if (_pin.isEmpty || _checking) return;
    HapticFeedback.selectionClick();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) {
            // Goyang kiri-kanan yang mengecil.
            final t = _shake.value;
            final dx = math.sin(t * math.pi * 6) * 12 * (1 - t);
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: Row(
            key: const Key('pin_dots'),
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < widget.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < _pin.length ? primary : Colors.transparent,
                    border: Border.all(color: i < _pin.length ? primary : context.ledgr.muted, width: 2),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Gap.xl),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [for (final d in row) _PadKey(label: d, onTap: () => _tap(d))],
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            widget.onBiometric == null
                ? const SizedBox(width: _PadKey.size + 2 * _PadKey.gap)
                : _PadKey(
                    keyName: 'pin_bio',
                    icon: Icons.fingerprint_rounded,
                    onTap: widget.enabled ? widget.onBiometric! : () {},
                  ),
            _PadKey(label: '0', onTap: () => _tap('0')),
            _PadKey(keyName: 'pin_del', icon: Icons.backspace_outlined, onTap: _backspace),
          ],
        ),
      ],
    );
  }
}

class _PadKey extends StatelessWidget {
  const _PadKey({this.label, this.icon, this.keyName, required this.onTap});
  final String? label;
  final IconData? icon;
  final String? keyName;
  final VoidCallback onTap;

  static const size = 72.0;
  static const gap = 10.0;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(gap),
      child: Material(
        color: label == null ? Colors.transparent : context.colors.surfaceContainerHighest,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key(keyName ?? 'pin_$label'),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: label != null
                  ? Text(label!, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700))
                  : Icon(icon, size: 28),
            ),
          ),
        ),
      ),
    );
  }
}
