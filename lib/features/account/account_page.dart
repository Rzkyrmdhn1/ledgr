import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/date_fmt.dart';
import '../../data/models.dart';
import '../../data/remote/auth_service.dart';
import '../../data/remote/cloud_backup.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';
import '../../state/sync.dart';

/// Akun Ledgr (F28, F29, F31): daftar, masuk, keluar lewat Supabase Auth,
/// backup & pulihkan data ke cloud.
///
/// Login bersifat opsional. Tanpa akun, aplikasi tetap dipakai penuh dalam
/// mode tamu dan semua data tersimpan di HP (database lokal). Data di HP
/// dicatat pemiliknya, supaya data satu akun tidak terlihat atau terunggah
/// ke akun lain di HP yang sama (temuan audit T2).
class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Akun')),
      body: user == null ? const _AuthForm() : _SignedIn(user: user),
    );
  }
}

class _SignedIn extends ConsumerStatefulWidget {
  const _SignedIn({required this.user});
  final AuthUser user;

  @override
  ConsumerState<_SignedIn> createState() => _SignedInState();
}

class _SignedInState extends ConsumerState<_SignedIn> {
  bool _busy = false;

  /// Pesan kalau pengecekan backup saat masuk gagal (misal offline).
  String? _linkError;

  @override
  void initState() {
    super.initState();
    // Baru masuk (atau sesi dipulihkan) dan data HP belum milik akun ini:
    // cek backup cloud lalu tentukan data mana yang dipakai.
    WidgetsBinding.instance.addPostFrameCallback((_) => _link());
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } on BackupFailure catch (e) {
      _snack(e.message);
    } on AuthFailure catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Menghubungkan data di HP dengan akun yang sedang masuk (aturan [decideSignIn]).
  Future<void> _link() async {
    if (!mounted || ref.read(syncProvider).ownerUserId == widget.user.id) return;
    setState(() {
      _busy = true;
      _linkError = null;
    });
    final sync = ref.read(syncProvider.notifier);
    try {
      final cloud = await sync.fetchCloud();
      if (!mounted) return;
      final owner = ref.read(syncProvider).ownerUserId;
      switch (decideSignIn(owner: owner, userId: widget.user.id, cloudHasData: cloud.isNotEmpty)) {
        case SignInCase.sameOwner:
          break;
        case SignInCase.guestNoCloud:
          await sync.claimLocalData();
          _snack('Data di HP ini sekarang tersimpan juga di akunmu.');
        case SignInCase.guestWithCloud:
          final useCloud = await _ask(
            key: 'dlg_guest_cloud',
            title: 'Akun ini sudah punya backup',
            body:
                'Backup di cloud berisi ${BackupSummary.of(cloud)}. Pilih data yang mau dipakai di HP ini. '
                'Kalau memilih data HP, backup lama di cloud akan diganti.',
            yes: 'Pakai data cloud',
            no: 'Pakai data HP ini',
          );
          if (useCloud == true) {
            await _applyCloud(cloud);
          } else if (useCloud == false) {
            await sync.claimLocalData();
            _snack('Data HP dipakai dan di-backup ke akunmu.');
          }
        case SignInCase.otherOwner:
          final replace = await _ask(
            key: 'dlg_other_owner',
            title: 'Data di HP ini milik akun lain',
            body:
                'Supaya data akun lain tidak terlihat atau ikut terunggah, data di HP ini akan diganti dengan '
                '${cloud.isEmpty ? 'buku baru untuk akunmu' : 'backup akunmu (${BackupSummary.of(cloud)})'}. '
                'Data akun sebelumnya yang belum di-backup akan hilang dari HP ini.',
            yes: 'Ganti data',
            no: 'Batal & keluar',
          );
          if (replace == true) {
            await _applyCloud(cloud);
          } else if (replace == false) {
            await ref.read(authProvider.notifier).signOut();
          }
      }
    } on BackupFailure catch (e) {
      if (mounted) setState(() => _linkError = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _applyCloud(List<Ledger> cloud) async {
    await ref.read(syncProvider.notifier).applyCloud(cloud);
    if (!mounted) return;
    if (cloud.isEmpty) {
      // Belum ada data: mulai dari setup awal (buku baru otomatis milik akun ini).
      context.go(Routes.onboarding);
    } else {
      _snack('Data dipulihkan: ${BackupSummary.of(cloud)}');
    }
  }

  Future<bool?> _ask({
    required String key,
    required String title,
    required String body,
    required String yes,
    required String no,
  }) => showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      key: Key(key),
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(key: const Key('dlg_no'), onPressed: () => Navigator.pop(context, false), child: Text(no)),
        FilledButton(key: const Key('dlg_yes'), onPressed: () => Navigator.pop(context, true), child: Text(yes)),
      ],
    ),
  );

  Future<void> _restore() => _run(() async {
    final cloud = await ref.read(syncProvider.notifier).fetchCloud();
    if (!mounted) return;
    if (cloud.isEmpty) {
      _snack('Belum ada backup di akun ini.');
      return;
    }
    final ok = await _ask(
      key: 'dlg_restore',
      title: 'Pulihkan dari cloud?',
      body: 'Data di HP ini akan diganti dengan backup terakhir (${BackupSummary.of(cloud)}).',
      yes: 'Pulihkan',
      no: 'Batal',
    );
    if (ok == true) await _applyCloud(cloud);
  });

  Future<void> _backup() => _run(() async {
    await ref.read(syncProvider.notifier).backupNow();
    _snack('Backup selesai: ${ref.read(syncProvider).message}');
  });

  Future<void> _signOut() async {
    final pending = ref.read(syncProvider).pending;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('dlg_sign_out'),
        title: const Text('Keluar dari akun?'),
        content: Text(
          'Pilih apa yang terjadi dengan data keuangan di HP ini. Backup di cloud tetap aman.'
          '${pending ? '\n\nAda perubahan yang belum di-backup.' : ''}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          TextButton(
            key: const Key('sign_out_wipe'),
            onPressed: () => Navigator.pop(context, 'wipe'),
            child: Text('Keluar & hapus data HP', style: TextStyle(color: context.ledgr.expense)),
          ),
          FilledButton(
            key: const Key('sign_out_keep'),
            onPressed: () => Navigator.pop(context, 'keep'),
            child: const Text('Keluar, data tetap di HP'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    await _run(() async {
      if (choice == 'wipe') await ref.read(syncProvider.notifier).forgetLocalData();
      await ref.read(authProvider.notifier).signOut();
      if (!mounted) return;
      if (choice == 'wipe') {
        context.go(Routes.onboarding);
      } else {
        _snack('Kamu sudah keluar. Data di HP tetap ada.');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final sync = ref.watch(syncProvider);
    final linked = sync.ownerUserId == u.id;
    final muted = context.ledgr.muted;
    final last = sync.lastBackupAt;
    final (IconData statusIcon, Color statusColor, String statusText) = switch (sync.status) {
      SyncStatus.syncing => (Icons.cloud_sync_rounded, context.colors.primary, 'Sedang backup...'),
      SyncStatus.offline => (Icons.cloud_off_rounded, context.ledgr.warning, sync.message ?? 'Offline'),
      SyncStatus.error => (Icons.error_outline_rounded, context.ledgr.expense, sync.message ?? 'Gagal'),
      _ when sync.pending => (Icons.cloud_upload_rounded, context.ledgr.warning, 'Ada perubahan yang belum di-backup'),
      _ => (
        Icons.cloud_done_rounded,
        context.ledgr.income,
        last == null ? 'Belum pernah backup' : 'Semua data sudah di-backup',
      ),
    };

    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        SurfaceCard(
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: context.colors.primary.withValues(alpha: 0.15),
                child: Icon(Icons.person_rounded, color: context.colors.primary),
              ),
              const SizedBox(width: Gap.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.nickname?.isNotEmpty == true ? u.nickname! : 'Akun Ledgr', style: context.text.titleMedium),
                    Text(
                      u.email,
                      key: const Key('account_email'),
                      style: TextStyle(color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        if (!linked)
          SurfaceCard(
            key: const Key('link_card'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Data di HP belum terhubung ke akun ini', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: Gap.xs),
                Text(
                  _linkError ?? 'Ledgr perlu mengecek backup akunmu dulu sebelum menghubungkan data.',
                  key: const Key('link_message'),
                  style: TextStyle(color: _linkError == null ? muted : context.ledgr.warning),
                ),
                const SizedBox(height: Gap.md),
                FilledButton.icon(
                  key: const Key('link_retry'),
                  onPressed: _busy ? null : _link,
                  icon: const Icon(Icons.link_rounded),
                  label: const Text('Cek backup & hubungkan'),
                ),
              ],
            ),
          )
        else ...[
          // ---------- Backup cloud (F29) ----------
          SurfaceCard(
            key: const Key('backup_card'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(statusIcon, color: statusColor),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Text(
                        statusText,
                        key: const Key('backup_status'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Text(
                  last == null
                      ? 'Backup terakhir: belum ada'
                      : 'Backup terakhir: ${formatDate(last)} ${formatTime(last)}',
                  key: const Key('backup_last'),
                  style: TextStyle(color: muted, fontSize: 12.5),
                ),
                const SizedBox(height: Gap.md),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('backup_now'),
                        onPressed: _busy || sync.status == SyncStatus.syncing ? null : _backup,
                        icon: const Icon(Icons.cloud_upload_rounded),
                        label: const Text('Backup'),
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('restore'),
                        onPressed: _busy || sync.status == SyncStatus.syncing ? null : _restore,
                        icon: const Icon(Icons.cloud_download_rounded),
                        label: const Text('Pulihkan'),
                      ),
                    ),
                  ],
                ),
                const Divider(height: Gap.xl),
                SwitchListTile(
                  key: const Key('auto_backup'),
                  contentPadding: EdgeInsets.zero,
                  value: sync.autoBackup,
                  onChanged: (v) => ref.read(syncProvider.notifier).setAutoBackup(v),
                  title: const Text('Backup otomatis', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    'Setelah data berubah dan saat Ledgr ditutup. Kalau offline, dicoba lagi nanti.',
                    style: TextStyle(color: muted, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Gap.sm),
        Text(
          'Data tetap tersimpan di HP dan bisa dipakai tanpa internet. Backup menyimpan salinannya di akunmu '
          'supaya bisa dipulihkan di HP lain. Data di cloud hanya bisa dibaca akunmu sendiri.',
          style: TextStyle(color: muted, fontSize: 12.5),
        ),
        const SizedBox(height: Gap.xl),
        OutlinedButton.icon(
          key: const Key('sign_out'),
          onPressed: _busy ? null : _signOut,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Keluar'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
        ),
      ],
    );
  }
}

class _AuthForm extends ConsumerStatefulWidget {
  const _AuthForm();

  @override
  ConsumerState<_AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends ConsumerState<_AuthForm> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _nickname = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Nama panggilan default = nama pemilik buku (diisi di sini, bukan lazy,
    // karena ref tidak boleh dipakai lagi saat dispose).
    _nickname.text = ref.read(ledgerProvider).book.ownerName;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authProvider.notifier);
    try {
      if (_register) {
        await auth.signUp(email: _email.text, password: _password.text, nickname: _nickname.text);
      } else {
        await auth.signIn(email: _email.text, password: _password.text);
      }
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(_register ? 'Akun berhasil dibuat' : 'Berhasil masuk')));
      }
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(Gap.lg),
        children: [
          Text(
            _register ? 'Bikin akun Ledgr' : 'Masuk ke akunmu',
            style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: Gap.xs),
          Text(
            'Opsional. Tanpa akun pun Ledgr tetap bisa dipakai, datanya tersimpan di HP ini.',
            style: TextStyle(color: context.ledgr.muted),
          ),
          const SizedBox(height: Gap.lg),
          SegmentedButton<bool>(
            key: const Key('auth_mode'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Masuk')),
              ButtonSegment(value: true, label: Text('Daftar')),
            ],
            selected: {_register},
            onSelectionChanged: (s) => setState(() {
              _register = s.first;
              _error = null;
            }),
          ),
          const SizedBox(height: Gap.lg),
          if (_register) ...[
            TextFormField(
              key: const Key('auth_nickname'),
              controller: _nickname,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Nama panggilan (opsional)'),
              validator: (v) => (v ?? '').trim().length > 30 ? 'Nama maksimal 30 karakter' : null,
            ),
            const SizedBox(height: Gap.md),
          ],
          TextFormField(
            key: const Key('auth_email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Email'),
            validator: AuthRules.email,
          ),
          const SizedBox(height: Gap.md),
          TextFormField(
            key: const Key('auth_password'),
            controller: _password,
            obscureText: !_showPassword,
            autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Kata sandi',
              helperText: _register ? 'Minimal ${AuthRules.minPassword} karakter' : null,
              suffixIcon: IconButton(
                tooltip: _showPassword ? 'Sembunyikan' : 'Tampilkan',
                icon: Icon(_showPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
            validator: _register ? AuthRules.newPassword : AuthRules.password,
          ),
          if (_error != null) ...[
            const SizedBox(height: Gap.md),
            Text(
              _error!,
              key: const Key('auth_error'),
              style: TextStyle(color: context.ledgr.expense, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: Gap.lg),
          FilledButton(
            key: const Key('auth_submit'),
            onPressed: _busy ? null : _submit,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(_register ? 'Daftar' : 'Masuk'),
          ),
        ],
      ),
    );
  }
}
