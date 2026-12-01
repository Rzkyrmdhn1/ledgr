import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/ledger_store.dart';
import '../data/models.dart';
import '../data/remote/auth_service.dart';
import '../data/remote/cloud_backup.dart';
import 'providers.dart';

/// Layanan backup cloud. Di `main.dart` diganti [SupabaseCloudBackup].
final cloudBackupProvider = Provider<CloudBackup>((ref) => const UnavailableCloudBackup());

enum SyncStatus { idle, syncing, done, offline, error }

class SyncState {
  const SyncState({
    this.status = SyncStatus.idle,
    this.ownerUserId,
    this.lastBackupAt,
    this.pending = false,
    this.autoBackup = true,
    this.message,
  });

  final SyncStatus status;

  /// Akun pemilik data di HP ini; null = data tamu (temuan audit T2).
  final String? ownerUserId;
  final DateTime? lastBackupAt;

  /// Ada perubahan yang belum di-backup.
  final bool pending;

  /// Backup otomatis beberapa detik setelah data berubah dan saat aplikasi ditutup.
  final bool autoBackup;
  final String? message;

  SyncState copyWith({
    SyncStatus? status,
    String? ownerUserId,
    bool clearOwner = false,
    DateTime? lastBackupAt,
    bool clearLastBackup = false,
    bool? pending,
    bool? autoBackup,
    String? message,
  }) => SyncState(
    status: status ?? this.status,
    ownerUserId: clearOwner ? null : (ownerUserId ?? this.ownerUserId),
    lastBackupAt: clearLastBackup ? null : (lastBackupAt ?? this.lastBackupAt),
    pending: pending ?? this.pending,
    autoBackup: autoBackup ?? this.autoBackup,
    message: message,
  );
}

/// Situasi saat seseorang masuk akun di HP ini.
enum SignInCase {
  /// Data di HP memang milik akun ini: tidak perlu tanya apa-apa.
  sameOwner,

  /// Data tamu dan akun ini belum punya backup: data HP langsung jadi milik akun.
  guestNoCloud,

  /// Data tamu, tetapi akun ini sudah punya backup: pengguna memilih data mana yang dipakai.
  guestWithCloud,

  /// Data di HP milik akun LAIN: data itu tidak boleh terlihat/terunggah ke akun ini.
  otherOwner,
}

/// Aturan keputusan saat masuk akun (fungsi murni, diuji unit test).
SignInCase decideSignIn({required String? owner, required String userId, required bool cloudHasData}) {
  if (owner == userId) return SignInCase.sameOwner;
  if (owner != null) return SignInCase.otherOwner;
  return cloudHasData ? SignInCase.guestWithCloud : SignInCase.guestNoCloud;
}

/// Backup & pemulihan data ke cloud + kepemilikan data lokal per akun.
class SyncNotifier extends Notifier<SyncState> {
  /// Jeda sebelum backup otomatis (perubahan beruntun digabung jadi satu backup).
  static const debounce = Duration(seconds: 4);
  static const retryOffline = Duration(minutes: 1);

  Timer? _timer;
  bool _replacing = false;
  Future<void>? _running;

  LedgerStore get _store => ref.read(ledgerStoreProvider);
  CloudBackup get _cloud => ref.read(cloudBackupProvider);
  AuthUser? get _user => ref.read(authProvider);

  @override
  SyncState build() {
    final s = ref.read(bootDataProvider).settings;
    ref.listen(ledgerProvider, (prev, next) {
      if (prev == null || identical(prev, next) || _replacing) return;
      _markPending();
    });
    // Keluar akun: hentikan jadwal backup.
    ref.listen(authProvider, (prev, next) {
      if (next == null) _timer?.cancel();
    });
    final lifecycle = AppLifecycleListener(
      onPause: () {
        if (state.pending && state.autoBackup) unawaited(backupNow(auto: true));
      },
      onResume: () {
        if (state.pending && state.autoBackup) _schedule(debounce);
      },
    );
    ref.onDispose(() {
      _timer?.cancel();
      lifecycle.dispose();
    });
    final owner = s[SettingKeys.ownerUserId];
    return SyncState(
      ownerUserId: owner == null || owner.isEmpty ? null : owner,
      lastBackupAt: DateTime.tryParse(s[SettingKeys.lastBackupAt] ?? ''),
      pending: s[SettingKeys.pendingBackup] == 'true',
      autoBackup: s[SettingKeys.autoBackup] != 'false',
    );
  }

  /// Backup boleh berjalan hanya kalau data di HP milik akun yang sedang masuk.
  bool get canBackup => _user != null && _user!.id == state.ownerUserId;

  void _markPending() {
    if (!state.pending) {
      state = state.copyWith(pending: true, status: state.status);
      _store.saveSetting(SettingKeys.pendingBackup, 'true');
    }
    if (state.autoBackup && canBackup) _schedule(debounce);
  }

  void _schedule(Duration after) {
    _timer?.cancel();
    if (!canBackup) return;
    _timer = Timer(after, () => backupNow(auto: true));
  }

  void setAutoBackup(bool on) {
    state = state.copyWith(autoBackup: on, status: state.status);
    _store.saveSetting(SettingKeys.autoBackup, '$on');
    if (on && state.pending) _schedule(debounce);
    if (!on) _timer?.cancel();
  }

  /// Mengirim semua data ke cloud. [auto] = dipanggil otomatis (galat tidak dilempar).
  Future<void> backupNow({bool auto = false}) async {
    // Kalau backup lain masih berjalan, tunggu lalu jalankan lagi (data mungkin berubah).
    if (_running != null) await _running;
    final user = _user;
    if (user == null || user.id != state.ownerUserId) {
      if (auto) return;
      throw const BackupFailure('Masuk ke akun pemilik data dulu untuk backup.');
    }
    _timer?.cancel();
    state = state.copyWith(status: SyncStatus.syncing);
    final job = () async {
      final books = ref.read(ledgerProvider.notifier).allLedgers;
      // Pengaman: daftar kosong tidak pernah dikirim, supaya backup di cloud
      // tidak terhapus karena kondisi HP yang belum disiapkan.
      if (books.isEmpty) throw const BackupFailure('Belum ada data untuk di-backup.');
      final summary = await _cloud.upload(user.id, books);
      final now = ref.read(clockProvider)();
      state = state.copyWith(status: SyncStatus.done, lastBackupAt: now, pending: false, message: '$summary');
      await _store.saveSetting(SettingKeys.lastBackupAt, now.toIso8601String());
      await _store.saveSetting(SettingKeys.pendingBackup, 'false');
    }();
    _running = job;
    try {
      await job;
    } on BackupFailure catch (e) {
      state = state.copyWith(status: e.offline ? SyncStatus.offline : SyncStatus.error, message: e.message);
      if (e.offline && state.autoBackup) _schedule(retryOffline);
      if (!auto) rethrow;
    } finally {
      _running = null;
    }
  }

  /// Membaca backup akun yang sedang masuk (tanpa mengubah data HP).
  Future<List<Ledger>> fetchCloud() => _cloud.download();

  /// Mengganti data HP dengan [books] (hasil [fetchCloud]) dan menjadikannya milik akun ini.
  Future<void> applyCloud(List<Ledger> books) async {
    final user = _user;
    if (user == null) throw const BackupFailure('Masuk ke akun dulu untuk memulihkan data.');
    _timer?.cancel();
    _replacing = true;
    try {
      await ref.read(ledgerProvider.notifier).replaceAll(books);
    } finally {
      _replacing = false;
    }
    if (books.isNotEmpty) {
      ref.read(settingsProvider.notifier).completeOnboarding();
    } else {
      ref.read(settingsProvider.notifier).resetOnboarding();
    }
    await _setOwner(user.id);
    final now = ref.read(clockProvider)();
    state = state.copyWith(status: SyncStatus.done, pending: false, lastBackupAt: now, message: 'Data dipulihkan');
    await _store.saveSetting(SettingKeys.pendingBackup, 'false');
    await _store.saveSetting(SettingKeys.lastBackupAt, now.toIso8601String());
  }

  /// Data tamu di HP dijadikan milik akun yang sedang masuk lalu di-backup.
  Future<void> claimLocalData() async {
    final user = _user;
    if (user == null) return;
    await _setOwner(user.id);
    state = state.copyWith(pending: true, status: state.status);
    await _store.saveSetting(SettingKeys.pendingBackup, 'true');
    await backupNow(auto: true);
  }

  /// Menghapus semua data keuangan dari HP (pilihan saat keluar akun).
  /// Data di cloud tidak disentuh.
  Future<void> forgetLocalData() async {
    _timer?.cancel();
    _replacing = true;
    try {
      await ref.read(ledgerProvider.notifier).replaceAll(const []);
    } finally {
      _replacing = false;
    }
    ref.read(settingsProvider.notifier).resetOnboarding();
    state = const SyncState().copyWith(autoBackup: state.autoBackup);
    await _store.saveSetting(SettingKeys.ownerUserId, '');
    await _store.saveSetting(SettingKeys.pendingBackup, 'false');
    await _store.saveSetting(SettingKeys.lastBackupAt, '');
  }

  Future<void> _setOwner(String id) async {
    state = state.copyWith(ownerUserId: id, status: state.status);
    await _store.saveSetting(SettingKeys.ownerUserId, id);
  }
}

final syncProvider = NotifierProvider<SyncNotifier, SyncState>(SyncNotifier.new);
