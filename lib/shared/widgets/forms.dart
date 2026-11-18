import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../core/utils/currency.dart';
import '../../core/utils/date_fmt.dart';

/// Komponen form bersama untuk halaman kelola (kantong, kategori, anggaran,
/// target, utang).

/// Panjang maksimal nama (sama dengan layar setup).
const int kNameMax = 30;

/// Validasi nama: wajib diisi dan maksimal [kNameMax] karakter.
String? validateName(String? v, String label) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return '$label wajib diisi';
  if (t.length > kNameMax) return '$label maksimal $kNameMax karakter';
  return null;
}

/// "Rp1.250.000" / "1.250.000" -> 1250000. Teks kosong -> 0.
int parseRupiah(String text) => int.tryParse(text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

/// Memformat angka saat diketik: 1250000 -> 1.250.000. Menolak lebih dari [kMaxAmount].
class RupiahInputFormatter extends TextInputFormatter {
  const RupiahInputFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final value = int.tryParse(digits);
    if (value == null || value > kMaxAmount) return oldValue;
    final text = groupDigits(value);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Isian nominal Rupiah dengan validasi (wajib > 0 kalau [required]).
class RupiahField extends StatelessWidget {
  const RupiahField({super.key, required this.controller, required this.label, this.required = true, this.helper});

  final TextEditingController controller;
  final String label;
  final bool required;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: const [RupiahInputFormatter()],
      decoration: InputDecoration(labelText: label, prefixText: 'Rp', helperText: helper),
      validator: (v) {
        if (required && parseRupiah(v ?? '') <= 0) return '$label harus lebih dari 0';
        return null;
      },
    );
  }
}

/// Warna pilihan untuk kantong/kategori.
const List<int> kChoiceColors = [
  0xFF00ADB5,
  0xFF22C55E,
  0xFF4C9AFF,
  0xFF8B5CF6,
  0xFFF472B6,
  0xFFFF8A4C,
  0xFFF5A524,
  0xFFEF4444,
  0xFF14B8A6,
  0xFF64748B,
];

class ColorChoice extends StatelessWidget {
  const ColorChoice({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Gap.sm,
      runSpacing: Gap.sm,
      children: [
        for (final c in kChoiceColors)
          InkWell(
            key: Key('color_$c'),
            onTap: () => onChanged(c),
            customBorder: const CircleBorder(),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Color(c),
                shape: BoxShape.circle,
                border: Border.all(color: c == value ? context.colors.onSurface : Colors.transparent, width: 3),
              ),
              child: c == value ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
            ),
          ),
      ],
    );
  }
}

class IconChoice extends StatelessWidget {
  const IconChoice({super.key, required this.keys, required this.value, required this.color, required this.onChanged});
  final List<String> keys;
  final String value;
  final Color color;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Gap.sm,
      runSpacing: Gap.sm,
      children: [
        for (final k in keys)
          InkWell(
            key: Key('icon_$k'),
            onTap: () => onChanged(k),
            borderRadius: BorderRadius.circular(Radii.md),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: k == value ? color.withValues(alpha: 0.2) : context.colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(color: k == value ? color : Colors.transparent, width: 2),
              ),
              child: Icon(iconFor(k), color: k == value ? color : context.ledgr.muted),
            ),
          ),
      ],
    );
  }
}

/// Pemilih tanggal opsional (bisa dikosongkan).
class OptionalDateField extends StatelessWidget {
  const OptionalDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.firstDate,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final DateTime firstDate;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: value ?? firstDate,
                  firstDate: firstDate,
                  lastDate: DateTime(firstDate.year + 10),
                );
                if (picked != null) onChanged(picked);
              },
              child: Text(value == null ? 'Tidak ada' : formatDate(value!)),
            ),
          ),
          if (value != null)
            IconButton(
              tooltip: 'Kosongkan',
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () => onChanged(null),
            ),
        ],
      ),
    );
  }
}

/// Membuka form sebagai lembar bawah yang ikut naik saat keyboard muncul.
Future<T?> showFormSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg), child: child),
  ),
);

/// Pesan singkat di bawah layar.
void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Konfirmasi hapus untuk data apa pun ([what] misal "kantong Dana").
Future<bool> confirmDelete(BuildContext context, String what) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Hapus $what?'),
      content: const Text('Data yang dihapus tidak bisa dikembalikan.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
        TextButton(
          key: const Key('confirm_delete_item'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(
            'Hapus',
            style: TextStyle(color: context.ledgr.expense, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Judul + tombol hapus (kalau mode edit) di atas form.
class FormHeader extends StatelessWidget {
  const FormHeader({super.key, required this.title, this.onDelete});
  final String title;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(title, style: context.text.titleMedium)),
        if (onDelete != null)
          IconButton(
            key: const Key('form_delete'),
            tooltip: 'Hapus',
            onPressed: onDelete,
            icon: Icon(Icons.delete_outline_rounded, color: context.ledgr.expense),
          ),
      ],
    );
  }
}
