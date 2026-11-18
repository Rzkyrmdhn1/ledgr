import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/icons.dart';
import '../../core/utils/currency.dart';
import '../../data/models.dart';
import '../../state/providers.dart';

/// Aksi-aksi untuk satu transaksi yang dipakai bersama oleh Riwayat dan Detail:
/// - konfirmasi sebelum menghapus (masukan uji coba #4);
/// - menu aksi cepat saat transaksi ditahan (masukan uji coba #5).

// ---------------------------------------------------------------------------
// Hapus dengan konfirmasi + Urungkan
// ---------------------------------------------------------------------------

/// Dialog "Hapus transaksi?". Mengembalikan true kalau pengguna menekan Hapus.
Future<bool> confirmDeleteTxn(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(Icons.delete_outline_rounded, color: context.ledgr.expense),
      title: const Text('Hapus transaksi?'),
      content: const Text('Saldo kantong akan dihitung ulang. Kamu masih bisa mengurungkan sesaat setelah menghapus.'),
      actions: [
        TextButton(
          key: const Key('cancel_delete'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        TextButton(
          key: const Key('confirm_delete'),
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

/// Pesan kalau menghapus [t] membuat saldo minus (misal pemasukan yang uangnya
/// sudah terpakai), selain itu null.
String? deleteBlockedReason(WidgetRef ref, Txn t) {
  final notifier = ref.read(ledgerProvider.notifier);
  final short = notifier.check(notifier.withoutTxn(t.id));
  return short == null ? null : 'Tidak bisa dihapus: ${InsufficientBalanceException(short).message}';
}

void _snack(ScaffoldMessengerState messenger, String text, {SnackBarAction? action}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), action: action));
}

/// Menghapus [t] (tanpa dialog; panggil [confirmDeleteTxn] dulu) lalu
/// menampilkan snackbar dengan tombol Urungkan. Mengembalikan true kalau terhapus.
bool deleteTxnWithUndo(WidgetRef ref, ScaffoldMessengerState messenger, Txn t) {
  final notifier = ref.read(ledgerProvider.notifier);
  try {
    final removed = notifier.deleteTxn(t.id);
    if (removed == null) return false;
    HapticFeedback.mediumImpact();
    _snack(
      messenger,
      'Transaksi dihapus',
      action: SnackBarAction(
        label: 'Urungkan',
        onPressed: () {
          try {
            notifier.restoreTxn(removed);
          } on InsufficientBalanceException catch (e) {
            _snack(messenger, 'Tidak bisa diurungkan: ${e.message}');
          }
        },
      ),
    );
    return true;
  } on InsufficientBalanceException catch (e) {
    HapticFeedback.heavyImpact();
    _snack(messenger, 'Tidak bisa dihapus: ${e.message}');
    return false;
  }
}

// ---------------------------------------------------------------------------
// Menu aksi cepat (tahan transaksi)
// ---------------------------------------------------------------------------

enum TxnAction { detail, edit, note, category, wallet, duplicate, copyAmount, delete }

class _ActionSpec {
  const _ActionSpec(this.action, this.icon, this.label, {this.danger = false});
  final TxnAction action;
  final IconData icon;
  final String label;
  final bool danger;
}

List<_ActionSpec> _specsFor(Txn t) => [
  const _ActionSpec(TxnAction.detail, Icons.visibility_outlined, 'Lihat detail'),
  const _ActionSpec(TxnAction.edit, Icons.edit_outlined, 'Edit'),
  const _ActionSpec(TxnAction.note, Icons.notes_rounded, 'Ubah catatan'),
  if (t.type != TxnType.transfer) const _ActionSpec(TxnAction.category, Icons.category_outlined, 'Ubah kategori'),
  _ActionSpec(
    TxnAction.wallet,
    Icons.account_balance_wallet_outlined,
    t.type == TxnType.transfer ? 'Ganti kantong asal' : 'Pindah kantong',
  ),
  const _ActionSpec(TxnAction.duplicate, Icons.copy_all_rounded, 'Duplikat ke hari ini'),
  const _ActionSpec(TxnAction.copyAmount, Icons.content_copy_rounded, 'Salin nominal'),
  const _ActionSpec(TxnAction.delete, Icons.delete_outline_rounded, 'Hapus', danger: true),
];

/// Membungkus satu baris transaksi supaya bisa ditahan.
///
/// Cara pakai menu:
/// 1. Tahan baris transaksi → menu muncul di dekat jari (HP bergetar halus).
/// 2. Tanpa mengangkat jari, geser ke pilihan (yang disentuh menyala) lalu
///    lepas untuk menjalankannya; atau angkat jari dulu lalu ketuk pilihan.
/// 3. Ketuk area gelap untuk menutup menu.
class TxnQuickActions extends ConsumerStatefulWidget {
  const TxnQuickActions({super.key, required this.txn, required this.child});

  final Txn txn;
  final Widget child;

  @override
  ConsumerState<TxnQuickActions> createState() => _TxnQuickActionsState();
}

class _TxnQuickActionsState extends ConsumerState<TxnQuickActions> {
  OverlayEntry? _entry;
  final _highlight = ValueNotifier<int?>(null);
  final _itemKeys = <GlobalKey>[];
  List<_ActionSpec> _specs = const [];
  Offset _pressAt = Offset.zero;
  bool _dragged = false;

  @override
  void dispose() {
    _removeMenu();
    _highlight.dispose();
    super.dispose();
  }

  void _removeMenu() {
    _entry?.remove();
    _entry = null;
    _highlight.value = null;
  }

  void _openMenu(Offset globalPos) {
    _removeMenu();
    HapticFeedback.mediumImpact();
    _pressAt = globalPos;
    _dragged = false;
    _specs = _specsFor(widget.txn);
    _itemKeys
      ..clear()
      ..addAll(List.generate(_specs.length, (_) => GlobalKey()));
    final overlay = Overlay.of(context);
    _entry = OverlayEntry(
      builder: (_) => _QuickMenuOverlay(
        anchor: globalPos,
        specs: _specs,
        itemKeys: _itemKeys,
        highlight: _highlight,
        onDismiss: _removeMenu,
        onSelect: _run,
      ),
    );
    overlay.insert(_entry!);
  }

  /// Indeks pilihan yang berada di bawah posisi jari [globalPos].
  int? _hitTest(Offset globalPos) {
    for (var i = 0; i < _itemKeys.length; i++) {
      final box = _itemKeys[i].currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.contains(globalPos)) return i;
    }
    return null;
  }

  void _onMove(LongPressMoveUpdateDetails d) {
    if ((d.globalPosition - _pressAt).distance > 8) _dragged = true;
    final hit = _hitTest(d.globalPosition);
    if (hit != _highlight.value) {
      if (hit != null) HapticFeedback.selectionClick();
      _highlight.value = hit;
    }
  }

  void _onEnd(LongPressEndDetails d) {
    // Jari dilepas di atas pilihan setelah digeser → jalankan. Kalau tidak
    // digeser, menu tetap terbuka supaya pilihan bisa diketuk.
    final hit = _dragged ? _hitTest(d.globalPosition) : null;
    if (hit != null) _run(_specs[hit].action);
  }

  Future<void> _run(TxnAction action) async {
    _removeMenu();
    if (!mounted) return;
    await runTxnAction(context, ref, widget.txn, action);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPressStart: (d) => _openMenu(d.globalPosition),
      onLongPressMoveUpdate: _onMove,
      onLongPressEnd: _onEnd,
      child: widget.child,
    );
  }
}

/// Lapisan menu: latar gelap + kartu pilihan yang muncul dengan animasi.
class _QuickMenuOverlay extends StatefulWidget {
  const _QuickMenuOverlay({
    required this.anchor,
    required this.specs,
    required this.itemKeys,
    required this.highlight,
    required this.onDismiss,
    required this.onSelect,
  });

  final Offset anchor;
  final List<_ActionSpec> specs;
  final List<GlobalKey> itemKeys;
  final ValueNotifier<int?> highlight;
  final VoidCallback onDismiss;
  final ValueChanged<TxnAction> onSelect;

  static const width = 236.0;
  static const itemHeight = 46.0;

  @override
  State<_QuickMenuOverlay> createState() => _QuickMenuOverlayState();
}

class _QuickMenuOverlayState extends State<_QuickMenuOverlay> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 180))..forward();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final menuH = widget.specs.length * _QuickMenuOverlay.itemHeight + 16;
    // Menu diletakkan di samping jari (tidak menutupi titik tekan) supaya jari
    // yang langsung diangkat tidak memilih apa pun secara tidak sengaja.
    final left = (widget.anchor.dx - _QuickMenuOverlay.width / 2).clamp(
      12.0,
      size.width - _QuickMenuOverlay.width - 12,
    );
    final spaceBelow = size.height - pad.bottom - widget.anchor.dy;
    final below = spaceBelow > menuH + 40;
    final top = below
        ? widget.anchor.dy + 28
        : (widget.anchor.dy - menuH - 28).clamp(pad.top + 8, size.height - menuH - 8).toDouble();
    final c = context.ledgr;

    return FadeTransition(
      opacity: _anim,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              key: const Key('menu_barrier'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onDismiss,
              child: ColoredBox(color: Colors.black.withValues(alpha: 0.45)),
            ),
          ),
          Positioned(
            left: left,
            top: top,
            width: _QuickMenuOverlay.width,
            child: ScaleTransition(
              scale: CurvedAnimation(parent: _anim, curve: Curves.easeOutBack),
              alignment: below ? Alignment.topCenter : Alignment.bottomCenter,
              child: Material(
                key: const Key('quick_menu'),
                color: context.colors.surfaceContainerHigh,
                elevation: 12,
                borderRadius: BorderRadius.circular(Radii.lg),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: ValueListenableBuilder<int?>(
                    valueListenable: widget.highlight,
                    builder: (context, hi, _) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (i, s) in widget.specs.indexed)
                          InkWell(
                            key: widget.itemKeys[i],
                            onTap: () => widget.onSelect(s.action),
                            child: AnimatedContainer(
                              key: Key('menu_${s.action.name}'),
                              duration: const Duration(milliseconds: 90),
                              height: _QuickMenuOverlay.itemHeight,
                              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                              color: hi == i
                                  ? (s.danger ? c.expense : context.colors.primary).withValues(alpha: 0.16)
                                  : Colors.transparent,
                              child: Row(
                                children: [
                                  Icon(s.icon, size: 20, color: s.danger ? c.expense : null),
                                  const SizedBox(width: Gap.md),
                                  Expanded(
                                    child: Text(
                                      s.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontWeight: FontWeight.w600, color: s.danger ? c.expense : null),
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
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Pelaksana aksi
// ---------------------------------------------------------------------------

/// Menjalankan satu aksi untuk transaksi [t]. Semua perubahan lewat
/// [LedgerNotifier], jadi aturan saldo tidak boleh minus tetap berlaku.
Future<void> runTxnAction(BuildContext context, WidgetRef ref, Txn t, TxnAction action) async {
  final messenger = ScaffoldMessenger.of(context);
  final notifier = ref.read(ledgerProvider.notifier);
  final ledger = ref.read(ledgerProvider);

  void apply(Txn updated, String done) {
    try {
      notifier.updateTxn(updated);
      _snack(messenger, done);
    } on InsufficientBalanceException catch (e) {
      HapticFeedback.heavyImpact();
      _snack(messenger, e.message);
    }
  }

  switch (action) {
    case TxnAction.detail:
      context.push(Routes.txn(t.id));
    case TxnAction.edit:
      context.push(Routes.addWith(editId: t.id));
    case TxnAction.note:
      final note = await _askNote(context, t.note);
      if (note != null) apply(t.copyWith(note: note), 'Catatan diperbarui');
    case TxnAction.category:
      final id = await _pickOne<Category>(
        context,
        title: 'Pindah ke kategori',
        items: ledger.categories.where((c) => c.type == t.type).toList(),
        selectedId: t.categoryId,
        idOf: (c) => c.id,
        labelOf: (c) => c.name,
        iconOf: (c) => (iconFor(c.iconKey), Color(c.color)),
      );
      if (id != null && id != t.categoryId) {
        apply(t.copyWith(categoryId: id), 'Kategori diubah ke ${ledger.categoryById(id)?.name}');
      }
    case TxnAction.wallet:
      final id = await _pickOne<Wallet>(
        context,
        title: t.type == TxnType.transfer ? 'Kantong asal' : 'Pindah ke kantong',
        items: ledger.wallets.where((w) => w.id != t.toWalletId).toList(),
        selectedId: t.walletId,
        idOf: (w) => w.id,
        labelOf: (w) => w.name,
        iconOf: (w) => (iconFor(w.iconKey), Color(w.color)),
      );
      if (id != null && id != t.walletId) {
        apply(t.copyWith(walletId: id), 'Dipindah ke ${ledger.walletById(id)?.name}');
      }
    case TxnAction.duplicate:
      try {
        final now = ref.read(clockProvider)();
        final newId = notifier.addTxn(
          type: t.type,
          amount: t.amount,
          walletId: t.walletId,
          toWalletId: t.toWalletId,
          categoryId: t.categoryId,
          date: now,
          note: t.note,
        );
        HapticFeedback.mediumImpact();
        _snack(
          messenger,
          'Diduplikat ke hari ini (${formatRupiah(t.amount)})',
          action: SnackBarAction(label: 'Urungkan', onPressed: () => notifier.deleteTxn(newId)),
        );
      } on InsufficientBalanceException catch (e) {
        HapticFeedback.heavyImpact();
        _snack(messenger, 'Tidak bisa diduplikat: ${e.message}');
      }
    case TxnAction.copyAmount:
      await Clipboard.setData(ClipboardData(text: '${t.amount}'));
      _snack(messenger, 'Nominal ${formatRupiah(t.amount)} disalin');
    case TxnAction.delete:
      final blocked = deleteBlockedReason(ref, t);
      if (blocked != null) {
        _snack(messenger, blocked);
        return;
      }
      if (!context.mounted || !await confirmDeleteTxn(context)) return;
      deleteTxnWithUndo(ref, messenger, t);
  }
}

Future<String?> _askNote(BuildContext context, String current) => showDialog<String>(
  context: context,
  builder: (_) => _NoteDialog(current: current),
);

/// Dialog ubah catatan. Stateful supaya controller dibuang setelah animasi
/// tutup dialog selesai (bukan saat Future selesai).
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.current});
  final String current;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _controller = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ubah catatan'),
      content: TextField(
        key: const Key('menu_note_field'),
        controller: _controller,
        autofocus: true,
        maxLength: 80,
        decoration: const InputDecoration(hintText: 'misal: makan siang bareng'),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          key: const Key('menu_note_save'),
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

Future<String?> _pickOne<T>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String? selectedId,
  required String Function(T) idOf,
  required String Function(T) labelOf,
  required (IconData, Color) Function(T) iconOf,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.sm),
            child: Text(title, style: context.text.titleMedium),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final item in items)
                  ListTile(
                    key: Key('menu_pick_${idOf(item)}'),
                    leading: Icon(iconOf(item).$1, color: iconOf(item).$2),
                    title: Text(labelOf(item)),
                    trailing: idOf(item) == selectedId
                        ? Icon(Icons.check_rounded, color: context.colors.primary)
                        : null,
                    onTap: () => Navigator.pop(context, idOf(item)),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
