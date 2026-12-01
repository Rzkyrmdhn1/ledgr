import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../models.dart';

/// Backup dan pemulihan data ke cloud (requirement F29 versi "backup & pulihkan").
///
/// Cara kerjanya seperti foto (snapshot): saat backup, isi cloud milik akun
/// dibuat **sama persis** dengan isi HP (baris baru/berubah dikirim, baris
/// yang sudah dihapus di HP ikut dihapus di cloud). Saat memulihkan, isi HP
/// diganti dengan isi cloud. Aturan konflik: perubahan terakhir yang di-backup
/// yang menang. Data di cloud dilindungi Row Level Security (hanya pemilik).
abstract class CloudBackup {
  /// Mengirim semua buku di HP ke cloud milik akun [userId].
  Future<BackupSummary> upload(String userId, List<Ledger> books);

  /// Membaca semua buku milik akun yang sedang masuk.
  Future<List<Ledger>> download();
}

/// Ringkasan isi backup (untuk pesan ke pengguna).
class BackupSummary {
  const BackupSummary(this.books, this.txns);
  factory BackupSummary.of(List<Ledger> list) => BackupSummary(list.length, list.fold(0, (s, l) => s + l.txns.length));
  final int books;
  final int txns;

  @override
  String toString() => '$books buku, $txns transaksi';
}

/// Galat backup dengan pesan ramah pengguna.
class BackupFailure implements Exception {
  const BackupFailure(this.message, {this.offline = false});
  final String message;

  /// true kalau penyebabnya tidak ada koneksi (akan dicoba lagi otomatis).
  final bool offline;

  @override
  String toString() => message;
}

// ---------------------------------------------------------------------------
// Konversi model <-> baris tabel Supabase (fungsi murni, diuji unit test)
// ---------------------------------------------------------------------------

/// Nama tabel Supabase (lihat `supabase/schema.sql`).
abstract final class CloudTables {
  static const books = 'books';
  static const wallets = 'wallets';
  static const categories = 'categories';
  static const transactions = 'transactions';
  static const budgets = 'budgets';
  static const goals = 'saving_goals';
  static const debts = 'debts';

  /// Urutan aman untuk mengunduh/menyisipkan (induk sebelum anak).
  static const all = [books, wallets, categories, transactions, budgets, goals, debts];
}

/// Semua baris satu atau beberapa buku, dikelompokkan per tabel.
typedef CloudRows = Map<String, List<Map<String, dynamic>>>;

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Mengubah satu buku menjadi baris-baris tabel cloud.
CloudRows ledgerToRows(String userId, Ledger l) {
  final b = l.book.id;
  Map<String, dynamic> base(String id) => {'user_id': userId, 'book_id': b, 'id': id};
  return {
    CloudTables.books: [
      {'user_id': userId, 'id': b, 'name': l.book.name, 'mode': l.book.mode.name, 'owner_name': l.book.ownerName},
    ],
    CloudTables.wallets: [
      for (final (i, w) in l.wallets.indexed)
        {
          ...base(w.id),
          'name': w.name,
          'type': w.type.name,
          'icon_key': w.iconKey,
          'color': w.color,
          'initial_balance': w.initialBalance,
          'sort_order': i,
        },
    ],
    CloudTables.categories: [
      for (final (i, c) in l.categories.indexed)
        {
          ...base(c.id),
          'name': c.name,
          'type': c.type.name,
          'icon_key': c.iconKey,
          'color': c.color,
          'cost_group': c.group?.name,
          'sort_order': i,
        },
    ],
    CloudTables.transactions: [
      for (final t in l.txns)
        {
          ...base(t.id),
          'type': t.type.name,
          'amount': t.amount,
          'wallet_id': t.walletId,
          'to_wallet_id': t.toWalletId,
          'category_id': t.categoryId,
          // Disimpan UTC, dikembalikan ke jam lokal saat dipulihkan.
          'date': t.date.toUtc().toIso8601String(),
          'note': t.note,
        },
    ],
    CloudTables.budgets: [
      for (final x in l.budgets) {...base(x.id), 'category_id': x.categoryId, 'limit_amount': x.limit},
    ],
    CloudTables.goals: [
      for (final g in l.goals)
        {
          ...base(g.id),
          'name': g.name,
          'icon_key': g.iconKey,
          'target': g.target,
          'saved': g.saved,
          'deadline': g.deadline == null ? null : _date(g.deadline!),
        },
    ],
    CloudTables.debts: [
      for (final d in l.debts)
        {
          ...base(d.id),
          'person': d.person,
          'amount': d.amount,
          'owed_to_me': d.owedToMe,
          'due_date': d.dueDate == null ? null : _date(d.dueDate!),
          'paid': d.paid,
        },
    ],
  };
}

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

int _int(Object? v) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

DateTime? _day(Object? v) {
  if (v == null) return null;
  final d = DateTime.tryParse('$v');
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

/// Menyusun kembali buku-buku dari baris tabel cloud.
/// Baris yang rusak/tidak dikenal dilewati supaya pemulihan tetap jalan.
List<Ledger> rowsToLedgers(CloudRows rows) {
  List<Map<String, dynamic>> of(String table, String bookId) {
    final list = [
      for (final r in rows[table] ?? const <Map<String, dynamic>>[])
        if (r['book_id'] == bookId) r,
    ];
    if (list.isNotEmpty && list.first.containsKey('sort_order')) {
      list.sort((a, b) => _int(a['sort_order']).compareTo(_int(b['sort_order'])));
    }
    return list;
  }

  final ledgers = <Ledger>[];
  for (final b in rows[CloudTables.books] ?? const <Map<String, dynamic>>[]) {
    final id = b['id'] as String;
    final txns = <Txn>[];
    for (final r in of(CloudTables.transactions, id)) {
      final date = DateTime.tryParse('${r['date']}');
      if (date == null) continue;
      txns.add(
        Txn(
          id: r['id'] as String,
          type: _enum(TxnType.values, r['type'], TxnType.expense),
          amount: _int(r['amount']),
          walletId: r['wallet_id'] as String,
          toWalletId: r['to_wallet_id'] as String?,
          categoryId: r['category_id'] as String?,
          date: date.toLocal(),
          note: (r['note'] as String?) ?? '',
        ),
      );
    }
    txns.sort((a, b) => b.date.compareTo(a.date));
    ledgers.add(
      Ledger(
        book: Book(
          id: id,
          name: (b['name'] as String?) ?? 'Buku',
          mode: _enum(BookMode.values, b['mode'], BookMode.personal),
          ownerName: (b['owner_name'] as String?) ?? '',
        ),
        wallets: [
          for (final r in of(CloudTables.wallets, id))
            Wallet(
              id: r['id'] as String,
              name: r['name'] as String,
              type: _enum(WalletType.values, r['type'], WalletType.other),
              iconKey: r['icon_key'] as String,
              color: _int(r['color']),
              initialBalance: _int(r['initial_balance']),
            ),
        ],
        categories: [
          for (final r in of(CloudTables.categories, id))
            Category(
              id: r['id'] as String,
              name: r['name'] as String,
              type: _enum(TxnType.values, r['type'], TxnType.expense),
              iconKey: r['icon_key'] as String,
              color: _int(r['color']),
              group: r['cost_group'] == null ? null : _enum(CostGroup.values, r['cost_group'], CostGroup.operating),
            ),
        ],
        txns: txns,
        budgets: [
          for (final r in of(CloudTables.budgets, id))
            Budget(id: r['id'] as String, categoryId: r['category_id'] as String, limit: _int(r['limit_amount'])),
        ],
        goals: [
          for (final r in of(CloudTables.goals, id))
            SavingGoal(
              id: r['id'] as String,
              name: r['name'] as String,
              iconKey: r['icon_key'] as String,
              target: _int(r['target']),
              saved: _int(r['saved']),
              deadline: _day(r['deadline']),
            ),
        ],
        debts: [
          for (final r in of(CloudTables.debts, id))
            Debt(
              id: r['id'] as String,
              person: r['person'] as String,
              amount: _int(r['amount']),
              owedToMe: r['owed_to_me'] == true,
              dueDate: _day(r['due_date']),
              paid: r['paid'] == true,
            ),
        ],
      ),
    );
  }
  return ledgers;
}

// ---------------------------------------------------------------------------
// Supabase
// ---------------------------------------------------------------------------

class SupabaseCloudBackup implements CloudBackup {
  SupabaseCloudBackup(this._client);
  final sb.SupabaseClient _client;

  /// Batas baris per permintaan (PostgREST Supabase membatasi 1.000 baris per baca).
  static const _page = 1000;
  static const _timeout = Duration(seconds: 25);

  @override
  Future<BackupSummary> upload(String userId, List<Ledger> books) => _guard(() async {
    if (_client.auth.currentUser?.id != userId) {
      throw const BackupFailure('Sesi akun berakhir. Masuk lagi untuk backup.');
    }
    final localIds = [for (final l in books) l.book.id];
    // 1. Buku yang sudah dihapus di HP: hapus di cloud (isinya ikut terhapus, cascade).
    final staleBooks = _client.from(CloudTables.books).delete().eq('user_id', userId);
    await (localIds.isEmpty ? staleBooks : staleBooks.not('id', 'in', localIds)).timeout(_timeout);
    if (books.isEmpty) return const BackupSummary(0, 0);

    final rows = [for (final l in books) ledgerToRows(userId, l)];
    List<Map<String, dynamic>> all(String t) => [for (final r in rows) ...r[t]!];
    await _upsert(CloudTables.books, all(CloudTables.books), 'user_id,id');

    for (final l in books) {
      final b = l.book.id;
      // 2. Hapus baris yang sudah tidak ada di HP. Transaksi & anggaran dulu,
      //    supaya kantong/kategori lama tidak lagi dirujuk.
      await _deleteMissing(CloudTables.transactions, userId, b, [for (final t in l.txns) t.id]);
      await _deleteMissing(CloudTables.budgets, userId, b, [for (final x in l.budgets) x.id]);
      await _deleteMissing(CloudTables.goals, userId, b, [for (final g in l.goals) g.id]);
      await _deleteMissing(CloudTables.debts, userId, b, [for (final d in l.debts) d.id]);
    }
    // 3. Kirim baris baru/berubah: induk (kantong, kategori) sebelum anak.
    const key = 'user_id,book_id,id';
    for (final t in [
      CloudTables.wallets,
      CloudTables.categories,
      CloudTables.transactions,
      CloudTables.budgets,
      CloudTables.goals,
      CloudTables.debts,
    ]) {
      await _upsert(t, all(t), key);
    }
    // 4. Kantong & kategori yang sudah dihapus di HP (kini tidak dirujuk lagi).
    for (final l in books) {
      await _deleteMissing(CloudTables.wallets, userId, l.book.id, [for (final w in l.wallets) w.id]);
      await _deleteMissing(CloudTables.categories, userId, l.book.id, [for (final c in l.categories) c.id]);
    }
    return BackupSummary.of(books);
  });

  Future<void> _upsert(String table, List<Map<String, dynamic>> rows, String onConflict) async {
    for (var i = 0; i < rows.length; i += 500) {
      final chunk = rows.sublist(i, i + 500 > rows.length ? rows.length : i + 500);
      await _client.from(table).upsert(chunk, onConflict: onConflict).timeout(_timeout);
    }
  }

  Future<void> _deleteMissing(String table, String userId, String bookId, List<String> keep) async {
    final q = _client.from(table).delete().eq('user_id', userId).eq('book_id', bookId);
    await (keep.isEmpty ? q : q.not('id', 'in', keep)).timeout(_timeout);
  }

  @override
  Future<List<Ledger>> download() => _guard(() async {
    if (_client.auth.currentUser == null) throw const BackupFailure('Masuk ke akun dulu untuk memulihkan data.');
    final rows = <String, List<Map<String, dynamic>>>{};
    for (final t in CloudTables.all) {
      final list = <Map<String, dynamic>>[];
      // RLS memastikan hanya baris milik akun ini yang terbaca.
      for (var from = 0; ; from += _page) {
        final page = await _client
            .from(t)
            .select()
            .order(t == CloudTables.books ? 'id' : 'book_id')
            .order('id')
            .range(from, from + _page - 1)
            .timeout(_timeout);
        list.addAll(page);
        if (page.length < _page) break;
      }
      rows[t] = list;
    }
    return rowsToLedgers(rows);
  });

  static Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on BackupFailure {
      rethrow;
    } on TimeoutException {
      throw const BackupFailure('Server tidak merespons. Nanti dicoba lagi.', offline: true);
    } on sb.PostgrestException catch (e) {
      if (e.code == 'P0001') throw const BackupFailure('Batas data akun di cloud tercapai.');
      if (e.code == '42501' || e.code == 'PGRST301') {
        throw const BackupFailure('Sesi akun tidak valid. Keluar lalu masuk lagi.');
      }
      throw BackupFailure('Backup ditolak server (kode ${e.code ?? '-'}).');
    } on sb.AuthException {
      throw const BackupFailure('Sesi akun berakhir. Masuk lagi untuk backup.');
    } catch (_) {
      // SocketException / ClientException: biasanya tidak ada internet.
      throw const BackupFailure('Tidak ada koneksi internet. Nanti dicoba lagi.', offline: true);
    }
  }
}

// ---------------------------------------------------------------------------
// Tanpa server dan palsu (test)
// ---------------------------------------------------------------------------

class UnavailableCloudBackup implements CloudBackup {
  const UnavailableCloudBackup();
  static const _f = BackupFailure('Backup cloud belum tersedia di perangkat ini.');

  @override
  Future<BackupSummary> upload(String userId, List<Ledger> books) async => throw _f;

  @override
  Future<List<Ledger>> download() async => throw _f;
}

/// Cloud palsu di memori: menyimpan baris per akun seperti tabel asli
/// (lewat [ledgerToRows]/[rowsToLedgers]), jadi konversinya ikut teruji.
class MemoryCloudBackup implements CloudBackup {
  MemoryCloudBackup({this.userId});
  final Map<String, CloudRows> _byUser = {};

  /// Akun yang sedang masuk (di test diambil dari FakeAuthService).
  final String? Function()? userId;

  /// Kalau diisi, setiap upload/download melempar galat ini (simulasi offline).
  BackupFailure? failWith;
  int uploads = 0;

  bool hasData(String userId) => (_byUser[userId]?[CloudTables.books] ?? const []).isNotEmpty;

  @override
  Future<BackupSummary> upload(String userId, List<Ledger> books) async {
    if (failWith != null) throw failWith!;
    uploads++;
    final rows = <String, List<Map<String, dynamic>>>{for (final t in CloudTables.all) t: []};
    for (final l in books) {
      ledgerToRows(userId, l).forEach((t, list) => rows[t]!.addAll(list));
    }
    _byUser[userId] = rows;
    return BackupSummary.of(books);
  }

  @override
  Future<List<Ledger>> download() async {
    if (failWith != null) throw failWith!;
    final rows = _byUser[userId?.call()];
    return rows == null ? const [] : rowsToLedgers(rows);
  }
}
