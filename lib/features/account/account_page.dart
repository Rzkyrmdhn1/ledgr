import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../data/remote/auth_service.dart';
import '../../shared/widgets/common.dart';
import '../../state/providers.dart';

/// Akun Ledgr (F31): daftar, masuk, keluar lewat Supabase Auth.
///
/// Login bersifat opsional. Tanpa akun, aplikasi tetap dipakai penuh dalam
/// mode tamu dan semua data tersimpan di HP (database lokal). Backup dan
/// sinkron data ke cloud dijadwalkan minggu 3.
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

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await ref.read(authProvider.notifier).signOut();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('Kamu sudah keluar. Data di HP tetap aman.')));
      }
    } on AuthFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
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
                      style: TextStyle(color: context.ledgr.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        SurfaceCard(
          child: Row(
            children: [
              Icon(Icons.cloud_sync_rounded, color: context.ledgr.muted),
              const SizedBox(width: Gap.md),
              const Expanded(child: Text('Backup & sinkron data ke cloud')),
              const SoonBadge('Soon'),
            ],
          ),
        ),
        const SizedBox(height: Gap.sm),
        Text(
          'Data transaksi saat ini tersimpan di perangkat ini. Setelah fitur backup hadir, '
          'data akan ikut tersimpan di akunmu dan bisa dipulihkan di HP lain.',
          style: TextStyle(color: context.ledgr.muted, fontSize: 12.5),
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
