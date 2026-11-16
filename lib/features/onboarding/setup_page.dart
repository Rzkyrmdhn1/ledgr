import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency.dart';
import '../../data/models.dart';
import '../../state/providers.dart';

/// Setup awal (F33 + F48): pilih mode Pribadi/Usaha, nama, nama buku,
/// dan kantong pertama. Ada pilihan memakai data contoh atau mulai kosong.
class SetupPage extends ConsumerStatefulWidget {
  const SetupPage({super.key});

  static const maxNameLength = 30;

  @override
  ConsumerState<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends ConsumerState<SetupPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _book = TextEditingController(text: 'Keuanganku');
  final _wallet = TextEditingController(text: 'Tunai');
  final _balance = TextEditingController();
  BookMode _mode = BookMode.personal;
  bool _sample = true;

  @override
  void dispose() {
    _name.dispose();
    _book.dispose();
    _wallet.dispose();
    _balance.dispose();
    super.dispose();
  }

  void _selectMode(BookMode m) {
    setState(() {
      // Ganti nama buku bawaan hanya kalau user belum mengubahnya.
      if (_book.text == 'Keuanganku' || _book.text == 'Usahaku') {
        _book.text = m == BookMode.business ? 'Usahaku' : 'Keuanganku';
      }
      if (_wallet.text == 'Tunai' || _wallet.text == 'Kas toko') {
        _wallet.text = m == BookMode.business ? 'Kas toko' : 'Tunai';
      }
      _mode = m;
    });
  }

  String? _requiredText(String? v, String label) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return '$label wajib diisi';
    if (t.length > SetupPage.maxNameLength) return '$label maksimal ${SetupPage.maxNameLength} karakter';
    return null;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    HapticFeedback.mediumImpact();
    final digits = _balance.text.replaceAll(RegExp(r'[^0-9]'), '');
    ref
        .read(ledgerProvider.notifier)
        .setupBook(
          mode: _mode,
          ownerName: _name.text.trim(),
          bookName: _book.text.trim(),
          withSampleData: _sample,
          walletName: _wallet.text.trim(),
          initialBalance: digits.isEmpty ? 0 : int.parse(digits),
        );
    ref.read(settingsProvider.notifier).completeOnboarding();
    context.go(Routes.home);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kenalan dulu, yuk')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.xl),
            children: [
              Text('Ledgr mau dipakai untuk apa?', style: context.text.titleMedium),
              const SizedBox(height: Gap.md),
              Row(
                children: [
                  Expanded(
                    child: _ModeCard(
                      key: const Key('mode_personal'),
                      icon: Icons.person_rounded,
                      title: 'Diri sendiri',
                      subtitle: 'Uang jajan, kos, tabungan',
                      selected: _mode == BookMode.personal,
                      onTap: () => _selectMode(BookMode.personal),
                    ),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: _ModeCard(
                      key: const Key('mode_business'),
                      icon: Icons.storefront_rounded,
                      title: 'Usaha',
                      subtitle: 'Omzet, biaya, laba rugi',
                      selected: _mode == BookMode.business,
                      onTap: () => _selectMode(BookMode.business),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xl),
              TextFormField(
                key: const Key('setup_name'),
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nama panggilan', hintText: 'misal: Rizki'),
                validator: (v) => _requiredText(v, 'Nama panggilan'),
              ),
              const SizedBox(height: Gap.md),
              TextFormField(
                key: const Key('setup_book'),
                controller: _book,
                decoration: const InputDecoration(labelText: 'Nama buku'),
                validator: (v) => _requiredText(v, 'Nama buku'),
              ),
              const SizedBox(height: Gap.lg),
              SwitchListTile(
                key: const Key('setup_sample'),
                contentPadding: EdgeInsets.zero,
                value: _sample,
                onChanged: (v) => setState(() => _sample = v),
                title: const Text('Isi dengan data contoh', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  _sample ? 'Cocok untuk mencoba semua fitur (data fiktif).' : 'Mulai dari nol dengan satu kantong.',
                  style: TextStyle(color: context.ledgr.muted),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                child: _sample
                    ? const SizedBox(width: double.infinity)
                    : Column(
                        children: [
                          const SizedBox(height: Gap.sm),
                          TextFormField(
                            key: const Key('setup_wallet'),
                            controller: _wallet,
                            decoration: const InputDecoration(labelText: 'Nama kantong pertama'),
                            validator: (v) => _sample ? null : _requiredText(v, 'Nama kantong'),
                          ),
                          const SizedBox(height: Gap.md),
                          TextFormField(
                            key: const Key('setup_balance'),
                            controller: _balance,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly, _RupiahFormatter()],
                            decoration: const InputDecoration(labelText: 'Saldo awal', prefixText: 'Rp'),
                            validator: (v) {
                              final digits = (v ?? '').replaceAll('.', '');
                              if (digits.length > 10 || (digits.isNotEmpty && int.parse(digits) > kMaxAmount)) {
                                return 'Saldo awal maksimal ${formatRupiah(kMaxAmount)}';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: Gap.xl),
              FilledButton(key: const Key('setup_submit'), onPressed: _submit, child: const Text('Masuk ke Ledgr')),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: selected ? primary.withValues(alpha: 0.12) : context.ledgr.card,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: selected ? primary : context.colors.outline, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Gap.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: selected ? primary : context.ledgr.muted, size: 28),
                    const Spacer(),
                    if (selected) Icon(Icons.check_circle_rounded, color: primary, size: 20),
                  ],
                ),
                const SizedBox(height: Gap.md),
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(color: context.ledgr.muted, fontSize: 12.5)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Memformat input angka jadi "1.250.000" saat diketik.
class _RupiahFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll('.', '');
    if (digits.isEmpty) return newValue.copyWith(text: '');
    final value = int.tryParse(digits);
    if (value == null) return oldValue;
    final text = groupDigits(value);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
