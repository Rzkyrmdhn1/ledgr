import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency.dart';
import '../../data/models.dart';
import '../../shared/widgets/forms.dart';
import '../../state/providers.dart';

/// Form tambah/ubah untuk halaman kelola (minggu 2, F10, F13, F16, F18, F19).
///
/// Semua form berupa lembar bawah. Perubahan lewat [LedgerNotifier] sehingga
/// otomatis tersimpan ke database dan aturan saldo tetap berlaku (misal
/// menurunkan saldo awal kantong yang uangnya sudah terpakai ditolak).

Future<void> showWalletEditor(BuildContext context, {Wallet? wallet}) =>
    showFormSheet(context, _WalletEditor(wallet: wallet));

Future<void> showCategoryEditor(BuildContext context, {required TxnType type, Category? category}) =>
    showFormSheet(context, _CategoryEditor(type: type, category: category));

Future<void> showBudgetEditor(BuildContext context, {String? categoryId}) =>
    showFormSheet(context, _BudgetEditor(categoryId: categoryId));

Future<void> showGoalEditor(BuildContext context, {SavingGoal? goal}) =>
    showFormSheet(context, _GoalEditor(goal: goal));

Future<void> showGoalDeposit(BuildContext context, SavingGoal goal) => showFormSheet(context, _GoalDeposit(goal: goal));

Future<void> showDebtEditor(BuildContext context, {Debt? debt}) => showFormSheet(context, _DebtEditor(debt: debt));

/// Kerangka form: header, isi, pesan galat, tombol simpan.
class _FormFrame extends StatelessWidget {
  const _FormFrame({
    required this.formKey,
    required this.title,
    required this.children,
    required this.onSave,
    this.onDelete,
    this.error,
  });

  final GlobalKey<FormState> formKey;
  final String title;
  final List<Widget> children;
  final VoidCallback onSave;
  final VoidCallback? onDelete;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormHeader(title: title, onDelete: onDelete),
          const SizedBox(height: Gap.sm),
          for (final w in children) ...[w, const SizedBox(height: Gap.md)],
          if (error != null) ...[
            Text(
              error!,
              key: const Key('form_message'),
              style: TextStyle(color: context.ledgr.expense, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: Gap.md),
          ],
          FilledButton(
            key: const Key('form_save'),
            onPressed: onSave,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Kantong
// ---------------------------------------------------------------------------

String walletTypeLabel(WalletType t) => switch (t) {
  WalletType.cash => 'Tunai',
  WalletType.bank => 'Bank',
  WalletType.ewallet => 'E-wallet',
  WalletType.other => 'Lainnya',
};

class _WalletEditor extends ConsumerStatefulWidget {
  const _WalletEditor({this.wallet});
  final Wallet? wallet;

  @override
  ConsumerState<_WalletEditor> createState() => _WalletEditorState();
}

class _WalletEditorState extends ConsumerState<_WalletEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.wallet?.name ?? '');
  late final _initial = TextEditingController(
    text: widget.wallet == null ? '' : groupDigits(widget.wallet!.initialBalance),
  );
  late WalletType _type = widget.wallet?.type ?? WalletType.ewallet;
  late int _color = widget.wallet?.color ?? kChoiceColors[2];
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _initial.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final n = ref.read(ledgerProvider.notifier);
    final initial = parseRupiah(_initial.text);
    try {
      if (widget.wallet == null) {
        n.addWallet(name: _name.text, type: _type, iconKey: _type.name, color: _color, initialBalance: initial);
      } else {
        n.updateWallet(
          widget.wallet!.copyWith(
            name: _name.text.trim(),
            type: _type,
            iconKey: _type.name,
            color: _color,
            initialBalance: initial,
          ),
        );
      }
      Navigator.pop(context);
      showMessage(context, widget.wallet == null ? 'Kantong ditambahkan' : 'Kantong diperbarui');
    } on InsufficientBalanceException catch (e) {
      setState(() => _error = 'Saldo awal terlalu kecil: ${e.message}');
    }
  }

  Future<void> _delete() async {
    final w = widget.wallet!;
    if (!await confirmDelete(context, 'kantong ${w.name}') || !mounted) return;
    try {
      ref.read(ledgerProvider.notifier).deleteWallet(w.id);
      Navigator.pop(context);
      showMessage(context, 'Kantong dihapus');
    } on LedgerRuleException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _FormFrame(
      formKey: _form,
      title: widget.wallet == null ? 'Tambah kantong' : 'Ubah kantong',
      onDelete: widget.wallet == null ? null : _delete,
      error: _error,
      onSave: _save,
      children: [
        TextFormField(
          key: const Key('wallet_name'),
          controller: _name,
          decoration: const InputDecoration(labelText: 'Nama kantong', hintText: 'misal: Dana, BRI'),
          validator: (v) => validateName(v, 'Nama kantong'),
        ),
        SegmentedButton<WalletType>(
          key: const Key('wallet_type'),
          showSelectedIcon: false,
          segments: [for (final t in WalletType.values) ButtonSegment(value: t, label: Text(walletTypeLabel(t)))],
          selected: {_type},
          onSelectionChanged: (s) => setState(() => _type = s.first),
        ),
        RupiahField(
          key: const Key('wallet_initial'),
          controller: _initial,
          label: 'Saldo awal',
          required: false,
          helper: 'Uang yang sudah ada di kantong ini sebelum mulai mencatat',
        ),
        ColorChoice(value: _color, onChanged: (c) => setState(() => _color = c)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Kategori
// ---------------------------------------------------------------------------

const _expenseIcons = [
  'makan', 'transport', 'kos', 'jajan', 'belanja', 'pendidikan', 'hiburan', 'kesehatan', 'tagihan', //
  'bahan', 'karyawan', 'sewa', 'listrik', 'ongkir', 'promosi', 'lainnya',
];
const _incomeIcons = ['uang_saku', 'gaji', 'freelance', 'penjualan', 'jasa', 'lainnya'];

class _CategoryEditor extends ConsumerStatefulWidget {
  const _CategoryEditor({required this.type, this.category});
  final TxnType type;
  final Category? category;

  @override
  ConsumerState<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends ConsumerState<_CategoryEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late String _icon = widget.category?.iconKey ?? (widget.type == TxnType.income ? 'gaji' : 'lainnya');
  late int _color = widget.category?.color ?? kChoiceColors[4];
  late CostGroup? _group = widget.category?.group ?? CostGroup.operating;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _showGroup => widget.type == TxnType.expense && ref.read(ledgerProvider).book.isBusiness;

  void _save() {
    if (!_form.currentState!.validate()) return;
    final ledger = ref.read(ledgerProvider);
    final name = _name.text.trim();
    final duplicate = ledger.categories.any(
      (c) => c.type == widget.type && c.id != widget.category?.id && c.name.toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) {
      setState(() => _error = 'Kategori "$name" sudah ada');
      return;
    }
    final n = ref.read(ledgerProvider.notifier);
    final group = _showGroup ? _group : null;
    if (widget.category == null) {
      n.addCategory(name: name, type: widget.type, iconKey: _icon, color: _color, group: group);
    } else {
      n.updateCategory(
        widget.category!.copyWith(name: name, iconKey: _icon, color: _color, group: group, clearGroup: group == null),
      );
    }
    Navigator.pop(context);
    showMessage(context, widget.category == null ? 'Kategori ditambahkan' : 'Kategori diperbarui');
  }

  Future<void> _delete() async {
    final c = widget.category!;
    if (!await confirmDelete(context, 'kategori ${c.name}') || !mounted) return;
    try {
      ref.read(ledgerProvider.notifier).deleteCategory(c.id);
      Navigator.pop(context);
      showMessage(context, 'Kategori dihapus');
    } on LedgerRuleException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _FormFrame(
      formKey: _form,
      title: widget.category == null ? 'Tambah kategori' : 'Ubah kategori',
      onDelete: widget.category == null ? null : _delete,
      error: _error,
      onSave: _save,
      children: [
        TextFormField(
          key: const Key('category_name'),
          controller: _name,
          decoration: const InputDecoration(labelText: 'Nama kategori'),
          validator: (v) => validateName(v, 'Nama kategori'),
        ),
        IconChoice(
          keys: widget.type == TxnType.income ? _incomeIcons : _expenseIcons,
          value: _icon,
          color: Color(_color),
          onChanged: (k) => setState(() => _icon = k),
        ),
        ColorChoice(value: _color, onChanged: (c) => setState(() => _color = c)),
        if (_showGroup)
          SegmentedButton<CostGroup>(
            key: const Key('category_group'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: CostGroup.operating, label: Text('Biaya operasional')),
              ButtonSegment(value: CostGroup.cogs, label: Text('HPP / bahan')),
            ],
            selected: {_group ?? CostGroup.operating},
            onSelectionChanged: (s) => setState(() => _group = s.first),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Anggaran
// ---------------------------------------------------------------------------

class _BudgetEditor extends ConsumerStatefulWidget {
  const _BudgetEditor({this.categoryId});

  /// Null = tambah anggaran baru.
  final String? categoryId;

  @override
  ConsumerState<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends ConsumerState<_BudgetEditor> {
  final _form = GlobalKey<FormState>();
  late final _limit = TextEditingController();
  String? _categoryId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.categoryId;
    final existing = ref.read(ledgerProvider).budgets.where((b) => b.categoryId == widget.categoryId).firstOrNull;
    if (existing != null) _limit.text = groupDigits(existing.limit);
  }

  @override
  void dispose() {
    _limit.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    if (_categoryId == null) {
      setState(() => _error = 'Pilih kategori dulu');
      return;
    }
    ref.read(ledgerProvider.notifier).setBudget(categoryId: _categoryId!, limit: parseRupiah(_limit.text));
    Navigator.pop(context);
    showMessage(context, 'Anggaran disimpan');
  }

  Future<void> _delete() async {
    if (!await confirmDelete(context, 'anggaran ini') || !mounted) return;
    ref.read(ledgerProvider.notifier).deleteBudget(widget.categoryId!);
    Navigator.pop(context);
    showMessage(context, 'Anggaran dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(ledgerProvider);
    final used = {for (final b in ledger.budgets) b.categoryId};
    // Kategori yang sudah punya anggaran tidak ditawarkan lagi (kecuali yang sedang diubah).
    final options = ledger.categories
        .where((c) => c.type == TxnType.expense && (!used.contains(c.id) || c.id == widget.categoryId))
        .toList();
    return _FormFrame(
      formKey: _form,
      title: widget.categoryId == null ? 'Tambah anggaran' : 'Ubah anggaran',
      onDelete: widget.categoryId == null ? null : _delete,
      error: _error,
      onSave: _save,
      children: [
        if (options.isEmpty)
          const Text('Semua kategori pengeluaran sudah punya anggaran.')
        else
          DropdownButtonFormField<String>(
            key: const Key('budget_category'),
            initialValue: _categoryId,
            decoration: const InputDecoration(labelText: 'Kategori'),
            items: [for (final c in options) DropdownMenuItem(value: c.id, child: Text(c.name))],
            onChanged: widget.categoryId != null ? null : (v) => setState(() => _categoryId = v),
          ),
        RupiahField(key: const Key('budget_limit'), controller: _limit, label: 'Batas per bulan'),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Target tabungan
// ---------------------------------------------------------------------------

const _goalIcons = ['laptop', 'liburan', 'darurat', 'motor', 'belanja', 'pendidikan', 'kos', 'lainnya'];

class _GoalEditor extends ConsumerStatefulWidget {
  const _GoalEditor({this.goal});
  final SavingGoal? goal;

  @override
  ConsumerState<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends ConsumerState<_GoalEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.goal?.name ?? '');
  late final _target = TextEditingController(text: widget.goal == null ? '' : groupDigits(widget.goal!.target));
  late String _icon = widget.goal?.iconKey ?? 'laptop';
  late DateTime? _deadline = widget.goal?.deadline;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final n = ref.read(ledgerProvider.notifier);
    final target = parseRupiah(_target.text);
    if (widget.goal == null) {
      n.addGoal(name: _name.text, iconKey: _icon, target: target, deadline: _deadline);
    } else {
      n.updateGoal(
        widget.goal!.copyWith(
          name: _name.text.trim(),
          iconKey: _icon,
          target: target,
          deadline: _deadline,
          clearDeadline: _deadline == null,
        ),
      );
    }
    Navigator.pop(context);
    showMessage(context, widget.goal == null ? 'Target ditambahkan' : 'Target diperbarui');
  }

  Future<void> _delete() async {
    final g = widget.goal!;
    if (!await confirmDelete(context, 'target ${g.name}') || !mounted) return;
    ref.read(ledgerProvider.notifier).deleteGoal(g.id);
    Navigator.pop(context);
    showMessage(context, 'Target dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.read(clockProvider)();
    return _FormFrame(
      formKey: _form,
      title: widget.goal == null ? 'Tambah target' : 'Ubah target',
      onDelete: widget.goal == null ? null : _delete,
      onSave: _save,
      children: [
        TextFormField(
          key: const Key('goal_name'),
          controller: _name,
          decoration: const InputDecoration(labelText: 'Mau nabung buat apa?', hintText: 'misal: Laptop baru'),
          validator: (v) => validateName(v, 'Nama target'),
        ),
        RupiahField(key: const Key('goal_target'), controller: _target, label: 'Target'),
        IconChoice(
          keys: _goalIcons,
          value: _icon,
          color: context.colors.primary,
          onChanged: (k) => setState(() => _icon = k),
        ),
        OptionalDateField(
          label: 'Tenggat (opsional)',
          value: _deadline,
          firstDate: DateTime(today.year, today.month, today.day),
          onChanged: (d) => setState(() => _deadline = d),
        ),
      ],
    );
  }
}

class _GoalDeposit extends ConsumerStatefulWidget {
  const _GoalDeposit({required this.goal});
  final SavingGoal goal;

  @override
  ConsumerState<_GoalDeposit> createState() => _GoalDepositState();
}

class _GoalDepositState extends ConsumerState<_GoalDeposit> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  bool _withdraw = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final amount = parseRupiah(_amount.text);
    try {
      ref.read(ledgerProvider.notifier).addToGoal(widget.goal.id, _withdraw ? -amount : amount);
      Navigator.pop(context);
      showMessage(context, _withdraw ? 'Tabungan diambil ${formatRupiah(amount)}' : 'Ditabung ${formatRupiah(amount)}');
    } on LedgerRuleException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _FormFrame(
      formKey: _form,
      title: widget.goal.name,
      error: _error,
      onSave: _save,
      children: [
        Text('Sudah terkumpul ${formatRupiah(widget.goal.saved)} dari ${formatRupiah(widget.goal.target)}'),
        SegmentedButton<bool>(
          key: const Key('goal_direction'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Tambah')),
            ButtonSegment(value: true, label: Text('Ambil')),
          ],
          selected: {_withdraw},
          onSelectionChanged: (s) => setState(() => _withdraw = s.first),
        ),
        RupiahField(key: const Key('goal_amount'), controller: _amount, label: 'Jumlah'),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Utang-piutang
// ---------------------------------------------------------------------------

class _DebtEditor extends ConsumerStatefulWidget {
  const _DebtEditor({this.debt});
  final Debt? debt;

  @override
  ConsumerState<_DebtEditor> createState() => _DebtEditorState();
}

class _DebtEditorState extends ConsumerState<_DebtEditor> {
  final _form = GlobalKey<FormState>();
  late final _person = TextEditingController(text: widget.debt?.person ?? '');
  late final _amount = TextEditingController(text: widget.debt == null ? '' : groupDigits(widget.debt!.amount));
  late bool _owedToMe = widget.debt?.owedToMe ?? false;
  late DateTime? _due = widget.debt?.dueDate;

  @override
  void dispose() {
    _person.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final n = ref.read(ledgerProvider.notifier);
    final amount = parseRupiah(_amount.text);
    if (widget.debt == null) {
      n.addDebt(person: _person.text, amount: amount, owedToMe: _owedToMe, dueDate: _due);
    } else {
      n.updateDebt(
        widget.debt!.copyWith(
          person: _person.text.trim(),
          amount: amount,
          owedToMe: _owedToMe,
          dueDate: _due,
          clearDueDate: _due == null,
        ),
      );
    }
    Navigator.pop(context);
    showMessage(context, widget.debt == null ? 'Catatan ditambahkan' : 'Catatan diperbarui');
  }

  Future<void> _delete() async {
    final d = widget.debt!;
    if (!await confirmDelete(context, 'catatan ${d.person}') || !mounted) return;
    ref.read(ledgerProvider.notifier).deleteDebt(d.id);
    Navigator.pop(context);
    showMessage(context, 'Catatan dihapus');
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.read(clockProvider)();
    return _FormFrame(
      formKey: _form,
      title: widget.debt == null ? 'Tambah utang / piutang' : 'Ubah catatan',
      onDelete: widget.debt == null ? null : _delete,
      onSave: _save,
      children: [
        SegmentedButton<bool>(
          key: const Key('debt_direction'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Aku berutang')),
            ButtonSegment(value: true, label: Text('Dia berutang')),
          ],
          selected: {_owedToMe},
          onSelectionChanged: (s) => setState(() => _owedToMe = s.first),
        ),
        TextFormField(
          key: const Key('debt_person'),
          controller: _person,
          decoration: const InputDecoration(labelText: 'Nama orang'),
          validator: (v) => validateName(v, 'Nama'),
        ),
        RupiahField(key: const Key('debt_amount'), controller: _amount, label: 'Jumlah'),
        OptionalDateField(
          label: 'Jatuh tempo (opsional)',
          value: _due,
          firstDate: DateTime(today.year - 1),
          onChanged: (d) => setState(() => _due = d),
        ),
      ],
    );
  }
}
