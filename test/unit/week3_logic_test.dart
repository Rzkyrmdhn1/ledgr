import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgr/data/dummy_data.dart';
import 'package:ledgr/data/finance_calc.dart';
import 'package:ledgr/data/local/database.dart';
import 'package:ledgr/data/local/ledger_store.dart';
import 'package:ledgr/data/models.dart';
import 'package:ledgr/data/remote/cloud_backup.dart';
import 'package:ledgr/features/lock/lock_service.dart';
import 'package:ledgr/features/report/pdf_report.dart';
import 'package:ledgr/features/report/report_data.dart';
import 'package:ledgr/services/notifications.dart';
import 'package:ledgr/state/sync.dart';

import '../helpers.dart';

/// Unit test logika minggu 3: konversi backup cloud, aturan masuk akun (T2),
/// peringatan anggaran, zona waktu pengingat, hash PIN, dan laporan PDF.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('backup cloud: konversi baris', () {
    for (final (name, l) in [
      ('Pribadi', DummyData.personal(today: kToday)),
      ('Usaha', DummyData.business(today: kToday)),
    ]) {
      test('$name: model -> baris -> model hasilnya sama (termasuk saldo)', () {
        final rows = ledgerToRows('user-1', l);
        expect(rows[CloudTables.transactions]!.every((r) => r['user_id'] == 'user-1'), isTrue);
        final back = rowsToLedgers(rows).single;
        expect(back.book.name, l.book.name);
        expect(back.book.mode, l.book.mode);
        expect(back.wallets.map((w) => w.id), l.wallets.map((w) => w.id), reason: 'urutan kantong tetap');
        expect(back.categories.map((c) => c.group), l.categories.map((c) => c.group));
        expect(back.txns.length, l.txns.length);
        for (final t in l.txns) {
          final b = back.txnById(t.id)!;
          expect(
            (b.type, b.amount, b.walletId, b.toWalletId, b.categoryId, b.note),
            (t.type, t.amount, t.walletId, t.toWalletId, t.categoryId, t.note),
          );
          expect(b.date, t.date, reason: 'tanggal disimpan UTC lalu kembali ke jam lokal');
        }
        expect(back.budgets.map((b) => b.limit), l.budgets.map((b) => b.limit));
        expect(
          back.goals.map((g) => g.deadline),
          l.goals.map((g) => g.deadline == null ? null : dateOnlyOf(g.deadline!)),
        );
        expect(back.debts.map((d) => (d.owedToMe, d.paid)), l.debts.map((d) => (d.owedToMe, d.paid)));
        for (final w in l.wallets) {
          expect(FinanceCalc.walletBalance(back, w.id), FinanceCalc.walletBalance(l, w.id), reason: w.name);
        }
      });
    }

    test('baris rusak dilewati, nilai tidak dikenal memakai cadangan', () {
      final rows = ledgerToRows(
        'u',
        DummyData.empty(mode: BookMode.personal, ownerName: 'A', bookName: 'B', walletName: 'Tunai', initialBalance: 0),
      );
      rows[CloudTables.transactions] = [
        {
          'book_id': 'book_1',
          'id': 't_rusak',
          'type': 'expense',
          'amount': 5,
          'wallet_id': 'w_1',
          'date': 'bukan-tanggal',
        },
        {
          'book_id': 'book_1',
          'id': 't_ok',
          'type': 'aneh',
          'amount': '7000',
          'wallet_id': 'w_1',
          'date': '2026-11-16T05:00:00Z',
        },
      ];
      final l = rowsToLedgers(rows).single;
      expect(l.txns.map((t) => t.id), ['t_ok']);
      expect(l.txns.single.type, TxnType.expense);
      expect(l.txns.single.amount, 7000);
    });

    test('cloud kosong menghasilkan daftar kosong', () => expect(rowsToLedgers({}), isEmpty));

    test('ringkasan backup', () {
      expect(
        BackupSummary.of([DummyData.personal(today: kToday)]).toString(),
        matches(RegExp(r'^1 buku, \d+ transaksi$')),
      );
    });
  });

  group('aturan saat masuk akun (temuan audit T2)', () {
    test('data milik akun yang sama: tidak bertanya', () {
      expect(decideSignIn(owner: 'a', userId: 'a', cloudHasData: true), SignInCase.sameOwner);
    });
    test('data tamu, akun belum punya backup: data HP jadi milik akun', () {
      expect(decideSignIn(owner: null, userId: 'a', cloudHasData: false), SignInCase.guestNoCloud);
    });
    test('data tamu, akun sudah punya backup: pengguna memilih', () {
      expect(decideSignIn(owner: null, userId: 'a', cloudHasData: true), SignInCase.guestWithCloud);
    });
    test('data milik akun lain: harus diganti, walau cloud kosong', () {
      expect(decideSignIn(owner: 'b', userId: 'a', cloudHasData: false), SignInCase.otherOwner);
      expect(decideSignIn(owner: 'b', userId: 'a', cloudHasData: true), SignInCase.otherOwner);
    });
  });

  group('penyimpanan: replaceAll (pulihkan / hapus data HP)', () {
    test('mengganti semua buku lalu dibuka ulang tetap sama; kosong = tidak ada buku', () async {
      final db = LedgrDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = DriftLedgerStore(db);
      await store.sync(null, DummyData.personal(today: kToday));
      await store.replaceAll([DummyData.business(today: kToday)]);
      await store.flush();
      final loaded = (await DriftLedgerStore(db).load()).books;
      expect(loaded.map((l) => l.book.mode), [BookMode.business]);
      expect(loaded.single.txns.length, DummyData.business(today: kToday).txns.length);

      await store.replaceAll(const []);
      await store.flush();
      expect((await DriftLedgerStore(db).load()).books, isEmpty);
    });
  });

  group('peringatan anggaran 80% / 100% (F17)', () {
    Ledger withExpense(Ledger l, int amount) => l.copyWith(
      txns: [
        Txn(id: 'x$amount', type: TxnType.expense, amount: amount, walletId: 'w_1', categoryId: 'c_x', date: kToday),
        ...l.txns,
      ],
    );
    final base =
        DummyData.empty(
          mode: BookMode.personal,
          ownerName: 'A',
          bookName: 'B',
          walletName: 'Tunai',
          initialBalance: 10000000,
        ).copyWith(
          categories: const [Category(id: 'c_x', name: 'Jajan', type: TxnType.expense, iconKey: 'snack', color: 0)],
          budgets: const [Budget(id: 'b', categoryId: 'c_x', limit: 100000)],
        );

    test('79% -> 80% (tepat di batas) memicu peringatan 80', () {
      final before = withExpense(base, 79000);
      final after = withExpense(before, 1000);
      final c = FinanceCalc.budgetCrossings(before, after, kToday);
      expect(c.single.category.name, 'Jajan');
      expect(FinanceCalc.budgetThreshold(c.single.ratio), 80);
    });

    test('85% -> 95% tidak diulang; 95% -> 100% memicu peringatan 100', () {
      final a = withExpense(base, 85000);
      final b = withExpense(a, 10000);
      expect(FinanceCalc.budgetCrossings(a, b, kToday), isEmpty);
      final c = withExpense(b, 5000);
      expect(FinanceCalc.budgetThreshold(FinanceCalc.budgetCrossings(b, c, kToday).single.ratio), 100);
    });

    test('langsung lompat 0% -> 150% hanya satu peringatan (100)', () {
      final c = FinanceCalc.budgetCrossings(base, withExpense(base, 150000), kToday);
      expect(c.length, 1);
      expect(FinanceCalc.budgetThreshold(c.single.ratio), 100);
    });

    test('pemasukan tidak memicu peringatan', () {
      final after = base.copyWith(
        txns: [Txn(id: 'i', type: TxnType.income, amount: 500000, walletId: 'w_1', categoryId: 'c_x', date: kToday)],
      );
      expect(FinanceCalc.budgetCrossings(base, after, kToday), isEmpty);
    });
  });

  group('pengingat harian (F39)', () {
    test('zona waktu Indonesia dan lainnya', () {
      expect(zoneNameForOffset(const Duration(hours: 7)), 'Asia/Jakarta');
      expect(zoneNameForOffset(const Duration(hours: 8)), 'Asia/Makassar');
      expect(zoneNameForOffset(const Duration(hours: 9)), 'Asia/Jayapura');
      expect(zoneNameForOffset(Duration.zero), 'UTC');
      expect(zoneNameForOffset(const Duration(hours: 3)), 'Etc/GMT-3');
      expect(zoneNameForOffset(const Duration(hours: -5)), 'Etc/GMT+5');
      expect(
        zoneNameForOffset(const Duration(hours: 5, minutes: 30)),
        'UTC',
        reason: 'zona setengah jam tidak dipetakan',
      );
    });

    test('jadwal berikutnya: belum lewat = hari ini, sudah lewat/tepat = besok', () {
      final now = DateTime(2026, 12, 31, 19, 59);
      expect(nextReminder(now, 20, 0), DateTime(2026, 12, 31, 20));
      expect(nextReminder(DateTime(2026, 12, 31, 20), 20, 0), DateTime(2027, 1, 1, 20), reason: 'pergantian tahun');
      expect(nextReminder(DateTime(2026, 12, 31, 21), 20, 0), DateTime(2027, 1, 1, 20));
    });
  });

  group('PIN (F27, N05)', () {
    test('hash: sama untuk PIN+salt sama, beda kalau salt beda, tidak memuat PIN asli', () {
      final h = hashPin('258014', 'garam');
      expect(hashPin('258014', 'garam'), h);
      expect(hashPin('258014', 'garam2'), isNot(h));
      expect(hashPin('258015', 'garam'), isNot(h));
      expect(h.contains('258014'), isFalse);
      expect(newSalt(), isNot(newSalt()));
    });

    test('validasi PIN baru: normal, batas, dan salah', () {
      expect(PinRules.validateNew('258014'), isNull);
      expect(PinRules.validateNew('102938'), isNull);
      expect(PinRules.validateNew('11111'), 'PIN harus 6 angka');
      expect(PinRules.validateNew('1234567'), 'PIN harus 6 angka');
      expect(PinRules.validateNew('12a456'), 'PIN harus 6 angka');
      expect(PinRules.validateNew('000000'), contains('angka sama'));
      expect(PinRules.validateNew('123456'), contains('berurutan'));
      expect(PinRules.validateNew('987654'), contains('berurutan'));
    });
  });

  group('laporan PDF (F25)', () {
    test('periode: bulan ini, bulan lalu (lintas tahun), 3 bulan, tahun ini', () {
      final jan = DateTime(2027, 1, 10);
      final last = ReportRange.of(ReportPeriod.lastMonth, jan);
      expect((last.start, last.end, last.label), (DateTime(2026, 12), DateTime(2027, 1), 'Desember 2026'));
      final three = ReportRange.of(ReportPeriod.last3Months, jan);
      expect((three.start, three.end, three.label), (DateTime(2026, 11), DateTime(2027, 2), 'Nov 2026 - Jan 2027'));
      expect(ReportRange.of(ReportPeriod.thisMonth, kToday).label, 'November 2026');
      expect(ReportRange.of(ReportPeriod.thisYear, kToday).monthly, isFalse);
    });

    test('angka laporan sama dengan perhitungan layar Statistik', () {
      final l = DummyData.personal(today: kToday);
      final r = ReportRange.of(ReportPeriod.thisMonth, kToday);
      final d = ReportData.build(l, r, kToday);
      final month = FinanceCalc.inMonth(l.txns, kToday);
      expect(d.income, FinanceCalc.sumOf(month, TxnType.income));
      expect(d.expense, FinanceCalc.sumOf(month, TxnType.expense));
      expect(d.totalBalance, FinanceCalc.totalBalance(l));
      expect(d.txns.length, month.length);
      expect(d.txns.first.date.isBefore(d.txns.last.date) || d.txns.length < 2, isTrue, reason: 'urut lama -> baru');
      expect(d.flow.length, 5, reason: 'November = 5 minggu');
      expect(d.profitLoss, isNull, reason: 'laba rugi hanya mode Usaha');
      expect(d.fileName, 'Ledgr_Keuanganku_November_2026.pdf');
    });

    test('mode Usaha memuat laba rugi; nama file aman dari karakter aneh', () {
      final l = DummyData.business(today: kToday, bookName: 'Kopi & Roti / 2');
      final d = ReportData.build(l, ReportRange.of(ReportPeriod.thisYear, kToday), kToday);
      expect(d.profitLoss, isNotNull);
      expect(d.flow.length, 12);
      expect(d.fileName, 'Ledgr_Kopi_Roti_2_Tahun_2026.pdf');
    });

    test('file PDF benar-benar terbentuk: data contoh, mode Usaha, dan buku kosong', () async {
      final assets = await ReportAssets.load();
      for (final l in [
        DummyData.personal(today: kToday),
        DummyData.business(today: kToday),
        DummyData.empty(
          mode: BookMode.personal,
          ownerName: 'A',
          bookName: 'Kosong',
          walletName: 'Tunai',
          initialBalance: 0,
        ),
      ]) {
        final d = ReportData.build(l, ReportRange.of(ReportPeriod.thisYear, kToday), kToday);
        final bytes = await buildReportPdf(d, assets);
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-', reason: l.book.name);
        expect(bytes.length, greaterThan(10000), reason: 'font + logo ikut tertanam');
      }
    });
  });

  test('kunci pengaturan baru tidak bentrok', () {
    final keys = [
      SettingKeys.themeMode,
      SettingKeys.paletteId,
      SettingKeys.hideAmounts,
      SettingKeys.onboarded,
      SettingKeys.activeBookId,
      SettingKeys.ownerUserId,
      SettingKeys.lastBackupAt,
      SettingKeys.autoBackup,
      SettingKeys.pendingBackup,
      SettingKeys.reminderEnabled,
      SettingKeys.reminderTime,
      SettingKeys.budgetAlerts,
      SettingKeys.lockDelay,
    ];
    expect(keys.toSet().length, keys.length);
  });
}

DateTime dateOnlyOf(DateTime d) => DateTime(d.year, d.month, d.day);
