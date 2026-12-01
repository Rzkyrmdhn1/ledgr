import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Akun yang sedang masuk.
class AuthUser {
  const AuthUser({required this.id, required this.email, this.nickname});
  final String id;
  final String email;
  final String? nickname;
}

/// Galat login/daftar dengan pesan yang ramah untuk pengguna.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Login opsional (requirement F31): aplikasi tetap bisa dipakai tanpa akun
/// ("mode tamu"). Antarmuka ini memisahkan UI dari Supabase supaya bisa diuji
/// dengan [FakeAuthService].
abstract class AuthService {
  AuthUser? get currentUser;

  /// Berubah setiap kali masuk/keluar (termasuk sesi yang dipulihkan saat aplikasi dibuka).
  Stream<AuthUser?> get changes;

  Future<AuthUser> signUp({required String email, required String password, String? nickname});
  Future<AuthUser> signIn({required String email, required String password});
  Future<void> signOut();
}

/// Validasi di sisi aplikasi sebelum menghubungi server.
abstract final class AuthRules {
  /// Batas untuk kata sandi baru saat mendaftar.
  static const minPassword = 8;
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? email(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'Email wajib diisi';
    if (!_email.hasMatch(t)) return 'Format email tidak valid';
    return null;
  }

  /// Saat masuk: cukup wajib diisi, supaya akun lama dengan sandi pendek tetap bisa login.
  static String? password(String? v) => (v ?? '').isEmpty ? 'Kata sandi wajib diisi' : null;

  /// Saat mendaftar: kata sandi baru harus memenuhi panjang minimal.
  static String? newPassword(String? v) {
    final required = password(v);
    if (required != null) return required;
    if (v!.length < minPassword) return 'Kata sandi minimal $minPassword karakter';
    return null;
  }
}

// ---------------------------------------------------------------------------
// Supabase
// ---------------------------------------------------------------------------

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this._client);
  final sb.SupabaseClient _client;

  static AuthUser? _map(sb.User? u) =>
      u == null ? null : AuthUser(id: u.id, email: u.email ?? '', nickname: u.userMetadata?['nickname'] as String?);

  @override
  AuthUser? get currentUser => _map(_client.auth.currentUser);

  @override
  Stream<AuthUser?> get changes => _client.auth.onAuthStateChange.map((s) => _map(s.session?.user));

  @override
  Future<AuthUser> signUp({required String email, required String password, String? nickname}) => _guard(() async {
    final res = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {if (nickname != null && nickname.trim().isNotEmpty) 'nickname': nickname.trim()},
    );
    // Konfirmasi email dimatikan di project, jadi sesi langsung ada.
    // Kalau suatu saat dinyalakan, sesi null dan pengguna harus cek email dulu.
    if (res.session == null || res.user == null) {
      throw const AuthFailure('Akun dibuat. Cek email untuk konfirmasi, lalu masuk.');
    }
    return _map(res.user)!;
  });

  @override
  Future<AuthUser> signIn({required String email, required String password}) => _guard(() async {
    final res = await _client.auth.signInWithPassword(email: email.trim(), password: password);
    return _map(res.user)!;
  });

  @override
  Future<void> signOut() => _guard(() => _client.auth.signOut());

  /// Menerjemahkan galat Supabase/jaringan ke pesan berbahasa Indonesia.
  static Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on AuthFailure {
      rethrow;
    } on sb.AuthException catch (e) {
      throw AuthFailure(messageFor(e.code, e.statusCode));
    } on TimeoutException {
      throw const AuthFailure('Server tidak merespons. Coba lagi sebentar lagi.');
    } catch (e) {
      // ClientException / SocketException: biasanya tidak ada internet.
      throw const AuthFailure('Tidak bisa terhubung ke server. Periksa koneksi internet.');
    }
  }

  /// Pesan untuk kode galat Supabase Auth (dipisah supaya bisa diuji).
  /// Pesan mentah dari server sengaja tidak ditampilkan ke pengguna.
  static String messageFor(String? code, String? status) => switch (code) {
    'invalid_credentials' => 'Email atau kata sandi salah.',
    'user_already_exists' || 'email_exists' => 'Email ini sudah terdaftar. Silakan masuk.',
    'weak_password' => 'Kata sandi terlalu lemah. Gunakan minimal ${AuthRules.minPassword} karakter.',
    'email_address_invalid' => 'Alamat email ditolak server. Pakai alamat email lain.',
    'over_request_rate_limit' ||
    'over_email_send_rate_limit' => 'Terlalu banyak percobaan. Tunggu beberapa menit lalu coba lagi.',
    'email_not_confirmed' => 'Email belum dikonfirmasi. Cek kotak masuk email kamu.',
    'signup_disabled' => 'Pendaftaran akun sedang ditutup.',
    _ => 'Layanan akun sedang bermasalah. Coba lagi nanti${status == null ? '.' : ' (kode $status).'}',
  };
}

// ---------------------------------------------------------------------------
// Tanpa server (Supabase gagal dimulai) dan palsu (test)
// ---------------------------------------------------------------------------

/// Dipakai kalau Supabase gagal dimulai: aplikasi tetap jalan dalam mode tamu.
class UnavailableAuthService implements AuthService {
  const UnavailableAuthService();
  static const _msg = 'Fitur akun belum tersedia di perangkat ini. Data tetap tersimpan di HP.';

  @override
  AuthUser? get currentUser => null;
  @override
  Stream<AuthUser?> get changes => const Stream.empty();
  @override
  Future<AuthUser> signIn({required String email, required String password}) async => throw const AuthFailure(_msg);
  @override
  Future<AuthUser> signUp({required String email, required String password, String? nickname}) async =>
      throw const AuthFailure(_msg);
  @override
  Future<void> signOut() async {}
}

/// Layanan akun palsu di memori untuk widget test (meniru aturan Supabase).
class FakeAuthService implements AuthService {
  final _users = <String, (String password, String? nickname, String id)>{};
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _current;

  @override
  AuthUser? get currentUser => _current;
  @override
  Stream<AuthUser?> get changes => _controller.stream;

  void _set(AuthUser? u) {
    _current = u;
    _controller.add(u);
  }

  @override
  Future<AuthUser> signUp({required String email, required String password, String? nickname}) async {
    final key = email.trim().toLowerCase();
    if (_users.containsKey(key)) throw AuthFailure(SupabaseAuthService.messageFor('user_already_exists', null));
    // Id tetap per akun (seperti Supabase), dipakai untuk aturan kepemilikan data.
    final id = 'u_${_users.length + 1}';
    _users[key] = (password, nickname, id);
    final u = AuthUser(id: id, email: key, nickname: nickname);
    _set(u);
    return u;
  }

  @override
  Future<AuthUser> signIn({required String email, required String password}) async {
    final key = email.trim().toLowerCase();
    final user = _users[key];
    if (user == null || user.$1 != password) {
      throw AuthFailure(SupabaseAuthService.messageFor('invalid_credentials', null));
    }
    final u = AuthUser(id: user.$3, email: key, nickname: user.$2);
    _set(u);
    return u;
  }

  @override
  Future<void> signOut() async => _set(null);
}
