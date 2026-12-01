import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';

import '../../data/local/ledger_store.dart';
import '../../state/providers.dart';

// ---------------------------------------------------------------------------
// Penyimpanan aman (PIN) dan biometrik
// ---------------------------------------------------------------------------

/// Penyimpanan rahasia kecil. Di Android memakai Keystore (flutter_secure_storage),
/// jadi hash PIN tidak tersimpan di database biasa (requirement N05).
abstract class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class DeviceSecureStore implements SecureStore {
  const DeviceSecureStore();
  static const _s = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _s.read(key: key);
  @override
  Future<void> write(String key, String value) => _s.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _s.delete(key: key);
}

class MemorySecureStore implements SecureStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Sidik jari / wajah (F27).
abstract class BiometricAuth {
  /// HP punya sensor dan sudah ada sidik jari yang terdaftar.
  Future<bool> canUse();
  Future<bool> authenticate(String reason);
}

class DeviceBiometricAuth implements BiometricAuth {
  final _auth = LocalAuthentication();

  @override
  Future<bool> canUse() async {
    try {
      return await _auth.isDeviceSupported() && (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        authMessages: const [
          AndroidAuthMessages(
            signInTitle: 'Buka Ledgr',
            signInHint: 'Sentuh sensor sidik jari',
            cancelButton: 'Pakai PIN',
          ),
        ],
      );
    } catch (_) {
      // Dibatalkan, terlalu banyak percobaan, atau sensor bermasalah: kembali ke PIN.
      return false;
    }
  }
}

class FakeBiometricAuth implements BiometricAuth {
  FakeBiometricAuth({this.available = true, this.succeed = true});
  bool available;
  bool succeed;
  int calls = 0;
  @override
  Future<bool> canUse() async => available;
  @override
  Future<bool> authenticate(String reason) async {
    calls++;
    return available && succeed;
  }
}

// ---------------------------------------------------------------------------
// Hash PIN
// ---------------------------------------------------------------------------

/// Kunci di [SecureStore].
abstract final class LockKeys {
  static const pinHash = 'ledgr_pin_hash';
  static const pinSalt = 'ledgr_pin_salt';
  static const biometric = 'ledgr_biometric';
}

abstract final class PinRules {
  static const length = 6;
  static const maxAttempts = 5;
  static const lockout = Duration(seconds: 30);

  /// PIN harus 6 angka dan tidak boleh terlalu mudah ditebak.
  static String? validateNew(String pin) {
    if (pin.length != length || !RegExp(r'^\d+$').hasMatch(pin)) return 'PIN harus $length angka';
    if (RegExp(r'^(\d)\1+$').hasMatch(pin)) return 'PIN terlalu mudah (angka sama semua)';
    if ('0123456789'.contains(pin) || '9876543210'.contains(pin)) return 'PIN terlalu mudah (angka berurutan)';
    return null;
  }
}

/// Hash PIN: SHA-256 diulang 20.000 kali dengan salt acak per perangkat.
/// PIN asli tidak pernah disimpan.
String hashPin(String pin, String salt) {
  List<int> bytes = utf8.encode('$salt:$pin');
  for (var i = 0; i < 20000; i++) {
    bytes = sha256.convert(bytes).bytes;
  }
  return base64Encode(bytes);
}

String newSalt([Random? rnd]) {
  final r = rnd ?? Random.secure();
  return base64Encode(List<int>.generate(16, (_) => r.nextInt(256)));
}

/// Perbandingan waktu-konstan supaya lama proses tidak membocorkan isi hash.
bool _sameHash(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}

// ---------------------------------------------------------------------------
// State kunci aplikasi
// ---------------------------------------------------------------------------

/// Isi penyimpanan aman yang dibaca saat aplikasi dibuka (di-override di `main.dart`).
class LockBoot {
  const LockBoot({this.pinHash, this.salt, this.biometric = false});
  final String? pinHash;
  final String? salt;
  final bool biometric;

  static Future<LockBoot> load(SecureStore s) async {
    try {
      return LockBoot(
        pinHash: await s.read(LockKeys.pinHash),
        salt: await s.read(LockKeys.pinSalt),
        biometric: await s.read(LockKeys.biometric) == '1',
      );
    } catch (_) {
      // Data Keystore rusak (misal setelah restore HP): anggap belum ada PIN.
      return const LockBoot();
    }
  }
}

final secureStoreProvider = Provider<SecureStore>((ref) => MemorySecureStore());
final biometricProvider = Provider<BiometricAuth>((ref) => FakeBiometricAuth(available: false));
final lockBootProvider = Provider<LockBoot>((ref) => const LockBoot());

class AppLockState {
  const AppLockState({
    this.enabled = false,
    this.biometric = false,
    this.locked = false,
    this.failed = 0,
    this.lockoutUntil,
    this.delaySeconds = 30,
  });

  /// PIN sudah dipasang.
  final bool enabled;
  final bool biometric;
  final bool locked;

  /// Jumlah PIN salah berturut-turut.
  final int failed;

  /// Setelah [PinRules.maxAttempts] kali salah, PIN tidak bisa dicoba sampai waktu ini.
  final DateTime? lockoutUntil;

  /// Kunci lagi setelah aplikasi ditinggal selama ini (requirement M02). 0 = langsung.
  final int delaySeconds;

  AppLockState copyWith({
    bool? enabled,
    bool? biometric,
    bool? locked,
    int? failed,
    DateTime? lockoutUntil,
    bool clearLockout = false,
    int? delaySeconds,
  }) => AppLockState(
    enabled: enabled ?? this.enabled,
    biometric: biometric ?? this.biometric,
    locked: locked ?? this.locked,
    failed: failed ?? this.failed,
    lockoutUntil: clearLockout ? null : (lockoutUntil ?? this.lockoutUntil),
    delaySeconds: delaySeconds ?? this.delaySeconds,
  );
}

/// Hasil memasukkan PIN.
enum PinResult { ok, wrong, lockedOut }

class LockNotifier extends Notifier<AppLockState> {
  String? _hash;
  String? _salt;

  SecureStore get _secure => ref.read(secureStoreProvider);
  DateTime get _now => ref.read(clockProvider)();

  /// Pilihan jeda kunci otomatis (detik).
  static const delays = [0, 30, 60, 300];

  @override
  AppLockState build() {
    final boot = ref.read(lockBootProvider);
    _hash = boot.pinHash;
    _salt = boot.salt;
    final enabled = _hash != null && _salt != null;
    final delay = int.tryParse(ref.read(bootDataProvider).settings[SettingKeys.lockDelay] ?? '');
    return AppLockState(
      enabled: enabled,
      biometric: enabled && boot.biometric,
      // Aplikasi selalu terkunci saat dibuka kalau PIN aktif.
      locked: enabled,
      delaySeconds: delays.contains(delay) ? delay! : 30,
    );
  }

  /// Sisa waktu tunggu setelah terlalu banyak salah (null = boleh mencoba).
  Duration? get lockoutLeft {
    final until = state.lockoutUntil;
    if (until == null) return null;
    final left = until.difference(_now);
    return left <= Duration.zero ? null : left;
  }

  /// Mengecek PIN. Salah 5 kali berturut-turut → tunggu 30 detik.
  PinResult check(String pin) {
    if (lockoutLeft != null) return PinResult.lockedOut;
    if (_hash != null && _salt != null && _sameHash(hashPin(pin, _salt!), _hash!)) {
      state = state.copyWith(failed: 0, clearLockout: true);
      return PinResult.ok;
    }
    final failed = state.failed + 1;
    if (failed >= PinRules.maxAttempts) {
      state = state.copyWith(failed: 0, lockoutUntil: _now.add(PinRules.lockout));
      return PinResult.lockedOut;
    }
    state = state.copyWith(failed: failed);
    return PinResult.wrong;
  }

  /// Membuka kunci dengan PIN.
  PinResult unlockWithPin(String pin) {
    final r = check(pin);
    if (r == PinResult.ok) state = state.copyWith(locked: false);
    return r;
  }

  Future<bool> unlockWithBiometric() async {
    if (!state.biometric) return false;
    final ok = await ref.read(biometricProvider).authenticate('Buka Ledgr dengan sidik jari');
    if (ok) state = state.copyWith(locked: false, failed: 0, clearLockout: true);
    return ok;
  }

  /// Memasang atau mengganti PIN.
  Future<void> setPin(String pin) async {
    final salt = newSalt();
    final hash = hashPin(pin, salt);
    await _secure.write(LockKeys.pinSalt, salt);
    await _secure.write(LockKeys.pinHash, hash);
    _salt = salt;
    _hash = hash;
    state = state.copyWith(enabled: true, locked: false, failed: 0, clearLockout: true);
  }

  /// Mematikan kunci aplikasi (PIN dan sidik jari dihapus).
  Future<void> disable() async {
    await _secure.delete(LockKeys.pinHash);
    await _secure.delete(LockKeys.pinSalt);
    await _secure.delete(LockKeys.biometric);
    _hash = null;
    _salt = null;
    state = state.copyWith(enabled: false, biometric: false, locked: false, failed: 0, clearLockout: true);
  }

  /// Menyalakan sidik jari butuh satu kali verifikasi sidik jari yang berhasil.
  Future<bool> setBiometric(bool on) async {
    if (on) {
      final bio = ref.read(biometricProvider);
      if (!await bio.canUse() || !await bio.authenticate('Konfirmasi sidik jari untuk Ledgr')) return false;
      await _secure.write(LockKeys.biometric, '1');
    } else {
      await _secure.delete(LockKeys.biometric);
    }
    state = state.copyWith(biometric: on);
    return true;
  }

  void setDelay(int seconds) {
    state = state.copyWith(delaySeconds: seconds);
    ref.read(ledgerStoreProvider).saveSetting(SettingKeys.lockDelay, '$seconds');
  }

  /// Dipanggil saat aplikasi kembali dari latar belakang setelah [away].
  void onResumed(Duration away) {
    if (state.enabled && !state.locked && away.inSeconds >= state.delaySeconds) {
      state = state.copyWith(locked: true);
    }
  }

  void lockNow() {
    if (state.enabled) state = state.copyWith(locked: true);
  }
}

final lockProvider = NotifierProvider<LockNotifier, AppLockState>(LockNotifier.new);
