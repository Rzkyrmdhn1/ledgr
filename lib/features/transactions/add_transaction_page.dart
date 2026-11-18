import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../core/utils/amount_input.dart';
import '../../core/utils/currency.dart';
import '../../core/utils/date_fmt.dart';
import '../../data/models.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';

/// Tambah / edit transaksi (F01, F02, F03, F04).
///
/// Validasi:
/// - nominal harus > 0 (tombol Simpan nonaktif kalau 0);
/// - pemasukan/pengeluaran wajib punya kategori;
/// - transfer: kantong asal dan tujuan harus berbeda;
/// - pengeluaran/transfer tidak boleh melebihi saldo kantong (masukan uji coba
///   #6): peringatan tampil langsung saat mengetik dan Simpan ditolak;
/// - tanggal tidak boleh di masa depan (date picker dibatasi sampai hari ini).
class AddTransactionPage extends ConsumerStatefulWidget {
  const AddTransactionPage({super.key, this.initialType = TxnType.expense, this.editId});

  final TxnType initialType;
  final String? editId;

  static const maxNoteLength = 80;

  @override
  ConsumerState<AddTransactionPage> createState() => _AddTransactionPageState();
}

class _AddTransactionPageState extends ConsumerState<AddTransactionPage> {
  late TxnType _type = widget.initialType;
  int _amount = 0;
  String? _categoryId;
  late String _walletId;
  String? _toWalletId;
  late DateTime _date;
  final _note = TextEditingController();
  Txn? _editing;

  /// Pesan validasi yang tampil di bawah nominal (bukan snackbar, supaya
  /// tidak menutupi tombol Simpan).
  String? _error;

  /// True setelah pengguna menekan Simpan padahal saldo tidak cukup: peringatan
  /// kuning berubah merah. Peringatan hilang sendiri begitu nominal/kantong diubah
  /// sampai saldo cukup.
  bool _blockedByBalance = false;

  @override
  void initState() {
    super.initState();
    final ledger = ref.read(ledgerProvider);
    final now = ref.read(clockProvider)();
    _walletId = ledger.wallets.first.id;
    _date = now;
    if (widget.editId != null) {
      final t = ledger.txnById(widget.editId!);
      if (t != null) {
        _editing = t;
        _type = t.type;
        _amount = t.amount;
        _categoryId = t.categoryId;
        _walletId = t.walletId;
        _toWalletId = t.toWalletId;
        _date = t.date;
        _note.text = t.note;
      }
    }
    if (_type == TxnType.transfer) _ensureToWallet(ledger);
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _ensureToWallet(Ledger ledger) {
    if (_toWalletId == null || _toWalletId == _walletId) {
      _toWalletId = ledger.wallets.where((w) => w.id != _walletId).firstOrNull?.id;
    }
  }

  // ---------- Keypad ----------

  void _press(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      final before = _amount;
      _amount = switch (key) {
        '⌫' => AmountInput.backspace(_amount),
        '000' => AmountInput.appendTripleZero(_amount),
        _ => AmountInput.appendDigit(_amount, int.parse(key)),
      };
      final rejected = before == _amount && key != '⌫' && _amount != 0;
      _error = rejected ? 'Nominal maksimal ${formatRupiah(kMaxAmount)}' : null;
    });
  }

  // ---------- Simpan ----------

  String? _validate(Ledger ledger) {
    if (_amount <= 0) return 'Nominal belum diisi';
    if (_type == TxnType.transfer) {
      if (ledger.wallets.length < 2) return 'Transfer butuh minimal 2 kantong';
      if (_toWalletId == null || _toWalletId == _walletId) return 'Kantong asal dan tujuan harus berbeda';
    } else if (_categoryId == null || ledger.categoryById(_categoryId)?.type != _type) {
      return 'Pilih kategori dulu';
    }
    return null;
  }

  /// Transaksi sesuai isian form saat ini (belum disimpan).
  Txn _candidate() => Txn(
    id: _editing?.id ?? '_draft',
    type: _type,
    amount: _amount,
    walletId: _walletId,
    toWalletId: _type == TxnType.transfer ? _toWalletId : null,
    categoryId: _type == TxnType.transfer ? null : _categoryId,
    date: _date,
    note: _note.text.trim(),
  );

  /// Pesan kalau isian ini membuat saldo kantong minus, selain itu null.
  String? _balanceIssue(Ledger ledger) {
    if (_amount <= 0 || _type == TxnType.income && _editing == null) return null;
    final notifier = ref.read(ledgerProvider.notifier);
    final draft = _candidate();
    final next = _editing != null ? notifier.withUpdated(draft) : ledger.copyWith(txns: [draft, ...ledger.txns]);
    final short = notifier.check(next);
    return short == null ? null : InsufficientBalanceException(short).message;
  }

  void _save() {
    final ledger = ref.read(ledgerProvider);
    final error = _validate(ledger);
    if (error != null) {
      HapticFeedback.heavyImpact();
      setState(() => _error = error);
      return;
    }
    if (_balanceIssue(ledger) != null) {
      HapticFeedback.heavyImpact();
      setState(() => _blockedByBalance = true);
      return;
    }
    final notifier = ref.read(ledgerProvider.notifier);
    final note = _note.text.trim();
    try {
      if (_editing != null) {
        notifier.updateTxn(
          _editing!.copyWith(
            type: _type,
            amount: _amount,
            walletId: _walletId,
            toWalletId: _toWalletId,
            categoryId: _categoryId,
            date: _date,
            note: note,
            clearCategory: _type == TxnType.transfer,
            clearToWallet: _type != TxnType.transfer,
          ),
        );
      } else {
        notifier.addTxn(
          type: _type,
          amount: _amount,
          walletId: _walletId,
          toWalletId: _toWalletId,
          categoryId: _categoryId,
          date: _date,
          note: note,
        );
      }
    } on InsufficientBalanceException catch (e) {
      // Pengaman kedua: notifier juga menolak saldo minus.
      HapticFeedback.heavyImpact();
      setState(() => _error = e.message);
      return;
    }
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    context.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(_editing != null ? 'Perubahan disimpan' : 'Tersimpan! ${formatRupiah(_amount)}')),
      );
  }

  // ---------- Pemilih ----------

  Future<void> _pickCategory(Ledger ledger) async {
    final cats = ledger.categories.where((c) => c.type == _type).toList();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pilih kategori', style: context.text.titleMedium),
              const SizedBox(height: Gap.md),
              GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                mainAxisSpacing: Gap.md,
                crossAxisSpacing: Gap.sm,
                childAspectRatio: 0.82,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final c in cats)
                    InkWell(
                      key: Key('cat_${c.id}'),
                      borderRadius: BorderRadius.circular(Radii.md),
                      onTap: () => Navigator.pop(context, c.id),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconBubble(icon: iconFor(c.iconKey), color: Color(c.color), size: 52),
                          const SizedBox(height: 6),
                          Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) {
      setState(() {
        _categoryId = picked;
        _error = null;
      });
    }
  }

  Future<void> _pickWallet(Ledger ledger, {required bool destination}) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              destination ? 'Ke kantong' : (_type == TxnType.transfer ? 'Dari kantong' : 'Pilih kantong'),
              style: context.text.titleMedium,
            ),
            const SizedBox(height: Gap.sm),
            for (final w in ledger.wallets)
              ListTile(
                key: Key('wallet_${destination ? 'to' : 'from'}_${w.id}'),
                minTileHeight: 56,
                leading: IconBubble(icon: iconFor(w.iconKey), color: Color(w.color), size: 40),
                title: Text(w.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: (destination ? _toWalletId : _walletId) == w.id
                    ? Icon(Icons.check_circle_rounded, color: context.colors.primary)
                    : null,
                onTap: () => Navigator.pop(context, w.id),
              ),
            const SizedBox(height: Gap.md),
          ],
        ),
      ),
    );
    if (picked == null) return;
    setState(() {
      _error = null;
      if (destination) {
        _toWalletId = picked;
      } else {
        _walletId = picked;
      }
    });
  }

  Future<void> _pickDate() async {
    final now = ref.read(clockProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(now) ? now : _date,
      firstDate: DateTime(now.year - 5),
      lastDate: now, // tidak boleh di masa depan
      helpText: 'Tanggal transaksi',
    );
    if (picked != null) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day, _date.hour, _date.minute));
    }
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(ledgerProvider);
    final today = ref.watch(clockProvider)();
    final business = ledger.book.isBusiness;
    final c = context.ledgr;
    final typeColor = switch (_type) {
      TxnType.expense => c.expense,
      TxnType.income => c.income,
      TxnType.transfer => c.transfer,
    };
    final cat = ledger.categoryById(_categoryId);
    final wallet = ledger.walletById(_walletId);
    final toWallet = ledger.walletById(_toWalletId);
    // Peringatan langsung (sebelum Simpan) kalau nominal melebihi saldo.
    final balanceWarning = _error == null ? _balanceIssue(ledger) : null;
    final message = _error ?? balanceWarning;
    final isError = _error != null || (_blockedByBalance && balanceWarning != null);
    final messageColor = isError ? c.expense : c.warning;

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing != null ? 'Edit transaksi' : 'Catat transaksi'),
        leading: IconButton(icon: const Icon(Icons.close_rounded), tooltip: 'Tutup', onPressed: () => context.pop()),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Jenis transaksi
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<TxnType>(
                  key: const Key('type_selector'),
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: TxnType.expense, label: Text(business ? 'Biaya' : 'Keluar')),
                    ButtonSegment(value: TxnType.income, label: Text(business ? 'Pendapatan' : 'Masuk')),
                    const ButtonSegment(value: TxnType.transfer, label: Text('Transfer')),
                  ],
                  selected: {_type},
                  onSelectionChanged: (s) => setState(() {
                    _type = s.first;
                    // Kategori lama tidak cocok dengan jenis baru.
                    if (ledger.categoryById(_categoryId)?.type != _type) {
                      _categoryId = null;
                    }
                    if (_type == TxnType.transfer) _ensureToWallet(ledger);
                  }),
                  style: SegmentedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    selectedBackgroundColor: typeColor.withValues(alpha: 0.18),
                    selectedForegroundColor: typeColor,
                  ),
                ),
              ),
            ),
            // Nominal + pesan validasi
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        // Teks biasa (tanpa animasi silang): sebelumnya angka lama dan baru
                        // tampil bertumpuk sesaat sehingga terlihat dobel saat mengetik cepat.
                        child: Text(
                          formatRupiah(_amount),
                          key: const Key('amount_display'),
                          style: TextStyle(
                            fontSize: 44,
                            fontWeight: FontWeight.w800,
                            fontFeatures: kTabular,
                            color: _amount == 0 ? c.muted : typeColor,
                          ),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: message == null
                            ? const SizedBox(height: 22)
                            : Padding(
                                key: ValueKey(message),
                                padding: const EdgeInsets.only(top: Gap.xs),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isError ? Icons.error_outline_rounded : Icons.warning_amber_rounded,
                                      size: 16,
                                      color: messageColor,
                                    ),
                                    const SizedBox(width: 4),
                                    // Flexible: pesan panjang turun ke baris baru, tidak overflow di layar kecil.
                                    Flexible(
                                      child: Text(
                                        message,
                                        key: Key(isError ? 'form_error' : 'balance_warning'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: messageColor, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Detail: kategori/kantong/tanggal/catatan
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
              child: Column(
                children: [
                  Row(
                    children: [
                      if (_type == TxnType.transfer) ...[
                        Expanded(
                          child: _PickerChip(
                            key: const Key('pick_from'),
                            icon: iconFor(wallet?.iconKey ?? 'other'),
                            label: wallet?.name ?? 'Dari',
                            caption: 'Dari',
                            onTap: () => _pickWallet(ledger, destination: false),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(Icons.arrow_forward_rounded, size: 18),
                        ),
                        Expanded(
                          child: _PickerChip(
                            key: const Key('pick_to'),
                            icon: iconFor(toWallet?.iconKey ?? 'other'),
                            label: toWallet?.name ?? 'Pilih',
                            caption: 'Ke',
                            onTap: () => _pickWallet(ledger, destination: true),
                          ),
                        ),
                      ] else ...[
                        Expanded(
                          child: _PickerChip(
                            key: const Key('pick_category'),
                            icon: iconFor(cat?.iconKey ?? 'lainnya'),
                            iconColor: cat == null ? null : Color(cat.color),
                            label: cat?.name ?? 'Pilih kategori',
                            caption: 'Kategori',
                            highlight: cat == null,
                            onTap: () => _pickCategory(ledger),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        Expanded(
                          child: _PickerChip(
                            key: const Key('pick_wallet'),
                            icon: iconFor(wallet?.iconKey ?? 'other'),
                            label: wallet?.name ?? '-',
                            caption: 'Kantong',
                            onTap: () => _pickWallet(ledger, destination: false),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: Gap.sm),
                  Row(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: _PickerChip(
                          key: const Key('pick_date'),
                          icon: Icons.calendar_today_rounded,
                          label: isSameDay(_date, today) ? 'Hari ini' : formatDate(_date),
                          caption: 'Tanggal',
                          onTap: _pickDate,
                        ),
                      ),
                      const SizedBox(width: Gap.sm),
                      Expanded(
                        child: TextField(
                          key: const Key('note_field'),
                          controller: _note,
                          maxLength: AddTransactionPage.maxNoteLength,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText: 'Catatan (opsional)',
                            counterText: '',
                            prefixIcon: Icon(Icons.edit_note_rounded),
                            contentPadding: EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.sm),
            // Keypad
            _Keypad(onKey: _press),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.md),
              child: FilledButton(
                key: const Key('save_txn'),
                onPressed: _amount > 0 ? _save : null,
                style: FilledButton.styleFrom(backgroundColor: typeColor, foregroundColor: Colors.white),
                child: Text(_editing != null ? 'Simpan perubahan' : 'Simpan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickerChip extends StatelessWidget {
  const _PickerChip({
    super.key,
    required this.icon,
    required this.label,
    required this.caption,
    required this.onTap,
    this.iconColor,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String caption;
  final VoidCallback onTap;
  final Color? iconColor;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final primary = context.colors.primary;
    return Material(
      color: Theme.of(context).inputDecorationTheme.fillColor,
      borderRadius: BorderRadius.circular(Radii.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: 6),
          decoration: highlight
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(Radii.md),
                  border: Border.all(color: primary.withValues(alpha: 0.6)),
                )
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: iconColor ?? (highlight ? primary : null)),
              const SizedBox(width: Gap.sm),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(caption, style: TextStyle(fontSize: 11, color: context.ledgr.muted)),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keypad angka 4x3: 1-9, 000, 0, hapus.
class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey});

  final ValueChanged<String> onKey;

  static const _keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '000', '0', '⌫'];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.md),
      child: Column(
        children: [
          for (var row = 0; row < 4; row++)
            Row(
              children: [
                for (var col = 0; col < 3; col++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: _Key(label: _keys[row * 3 + col], onTap: onKey),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.onTap});

  final String label;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final isBack = label == '⌫';
    return Material(
      color: context.ledgr.card,
      borderRadius: BorderRadius.circular(Radii.md),
      child: InkWell(
        key: Key('key_$label'),
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: () => onTap(label),
        child: SizedBox(
          height: 54,
          child: Center(
            child: isBack
                ? const Icon(Icons.backspace_outlined, semanticLabel: 'Hapus')
                : Text(label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }
}
