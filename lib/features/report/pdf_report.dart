import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/currency.dart';
import '../../core/utils/date_fmt.dart';
import '../../data/finance_calc.dart';
import '../../data/models.dart';
import 'report_data.dart';

/// Font dan logo untuk PDF, dibaca dari aset aplikasi (font Plus Jakarta Sans
/// mendukung semua huruf yang dipakai, termasuk tanda panah dan titik ribuan).
class ReportAssets {
  const ReportAssets({required this.regular, required this.bold, this.logo});
  final pw.Font regular;
  final pw.Font bold;
  final Uint8List? logo;

  static Future<ReportAssets> load() async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/PlusJakartaSans-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf'));
    final logo = (await rootBundle.load('assets/icon/ledgr_icon_512.png')).buffer.asUint8List();
    return ReportAssets(regular: regular, bold: bold, logo: logo);
  }
}

// Warna laporan (netral supaya rapi saat dicetak hitam-putih).
const _ink = PdfColor.fromInt(0xFF1B1E24);
const _muted = PdfColor.fromInt(0xFF6B7280);
const _line = PdfColor.fromInt(0xFFE5E7EB);
const _soft = PdfColor.fromInt(0xFFF3F4F6);
const _green = PdfColor.fromInt(0xFF0E9F6E);
const _red = PdfColor.fromInt(0xFFE02424);

/// Membuat laporan keuangan PDF (F25): ringkasan, laba rugi (mode Usaha),
/// grafik arus kas, pengeluaran/pemasukan per kategori, saldo kantong, dan
/// daftar transaksi. Mengembalikan isi file PDF.
Future<Uint8List> buildReportPdf(ReportData d, ReportAssets a) async {
  final doc = pw.Document(title: 'Laporan Keuangan ${d.book.name}', author: d.book.ownerName, creator: 'Ledgr');
  final business = d.book.isBusiness;
  final inLabel = business ? 'Pendapatan' : 'Pemasukan';
  final outLabel = business ? 'Biaya' : 'Pengeluaran';

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 40),
      maxPages: 500,
      theme: pw.ThemeData.withFont(base: a.regular, bold: a.bold).copyWith(
        defaultTextStyle: pw.TextStyle(font: a.regular, fontSize: 10, color: _ink),
      ),
      footer: (ctx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 12),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Dibuat dengan Ledgr · ${formatDate(d.generatedAt)} ${formatTime(d.generatedAt)}',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
            pw.Text(
              'Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ],
        ),
      ),
      build: (ctx) => [
        _header(d, a),
        pw.SizedBox(height: 18),
        // ---------- Ringkasan ----------
        pw.Row(
          children: [
            _stat(inLabel, formatRupiah(d.income), _green),
            pw.SizedBox(width: 8),
            _stat(outLabel, formatRupiah(d.expense), _red),
            pw.SizedBox(width: 8),
            _stat('Selisih', formatRupiah(d.net, withSign: true), d.net >= 0 ? _green : _red),
            pw.SizedBox(width: 8),
            _stat('Saldo semua kantong', formatRupiah(d.totalBalance), _ink),
          ],
        ),
        if (d.profitLoss != null) ...[_title('Laba rugi'), _profitLoss(d.profitLoss!)],
        _title('Arus kas ${d.range.monthly ? 'per minggu' : 'per bulan'}'),
        _flowChart(d.flow, inLabel, outLabel),
        _title('$outLabel per kategori'),
        _categoryTable(d.expenseByCategory, _red),
        _title('$inLabel per kategori'),
        _categoryTable(d.incomeByCategory, _green),
        _title('Saldo kantong (saat laporan dibuat)'),
        _table(
          headers: const ['Kantong', 'Saldo'],
          rows: [
            for (final w in d.wallets) [w.name, formatRupiah(w.balance)],
            ['Total', formatRupiah(d.totalBalance)],
          ],
          rightCols: const {1},
          boldLast: true,
        ),
        _title('Daftar transaksi (${d.txns.length})'),
        if (d.txns.isEmpty)
          _empty('Belum ada transaksi di periode ini.')
        else
          _table(
            headers: const ['Tanggal', 'Keterangan', 'Kantong', 'Catatan', 'Nominal'],
            rows: [
              for (final t in d.txns)
                [
                  '${formatDate(t.date)}\n${formatTime(t.date)}',
                  d.describe(t),
                  d.walletName[t.walletId] ?? '-',
                  t.note,
                  switch (t.type) {
                    TxnType.income => formatRupiah(t.amount, withSign: true),
                    TxnType.expense => formatRupiah(-t.amount),
                    TxnType.transfer => formatRupiah(t.amount),
                  },
                ],
            ],
            rightCols: const {4},
            widths: const {
              0: pw.FixedColumnWidth(68),
              1: pw.FlexColumnWidth(3),
              2: pw.FlexColumnWidth(2),
              3: pw.FlexColumnWidth(3),
              4: pw.FixedColumnWidth(82),
            },
          ),
        pw.SizedBox(height: 10),
        pw.Text(
          'Catatan: transfer antar kantong tidak dihitung sebagai $inLabel atau $outLabel.',
          style: const pw.TextStyle(fontSize: 8, color: _muted),
        ),
      ],
    ),
  );
  return doc.save();
}

pw.Widget _header(ReportData d, ReportAssets a) => pw.Row(
  crossAxisAlignment: pw.CrossAxisAlignment.center,
  children: [
    if (a.logo != null)
      pw.ClipRRect(
        horizontalRadius: 10,
        verticalRadius: 10,
        child: pw.Image(pw.MemoryImage(a.logo!), width: 46, height: 46),
      ),
    if (a.logo != null) pw.SizedBox(width: 12),
    pw.Expanded(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Laporan Keuangan', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 2),
          pw.Text(
            '${d.book.name} (${d.book.isBusiness ? 'Usaha' : 'Pribadi'}) · ${d.book.ownerName}',
            style: const pw.TextStyle(color: _muted),
          ),
        ],
      ),
    ),
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Text('Periode', style: const pw.TextStyle(fontSize: 8, color: _muted)),
        pw.Text(d.range.label, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
        pw.Text(
          '${formatDate(d.range.start)} - ${formatDate(d.range.end.subtract(const Duration(days: 1)))}',
          style: const pw.TextStyle(fontSize: 8, color: _muted),
        ),
      ],
    ),
  ],
);

pw.Widget _stat(String label, String value, PdfColor color) => pw.Expanded(
  child: pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(color: _soft, borderRadius: pw.BorderRadius.circular(8)),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _muted)),
        pw.SizedBox(height: 4),
        pw.Text(
          value,
          style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: color),
        ),
      ],
    ),
  ),
);

pw.Widget _title(String text) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 18, bottom: 6),
  child: pw.Text(text, style: pw.TextStyle(fontSize: 12.5, fontWeight: pw.FontWeight.bold)),
);

pw.Widget _empty(String text) => pw.Container(
  width: double.infinity,
  padding: const pw.EdgeInsets.all(10),
  decoration: pw.BoxDecoration(color: _soft, borderRadius: pw.BorderRadius.circular(6)),
  child: pw.Text(text, style: const pw.TextStyle(color: _muted)),
);

pw.Widget _profitLoss(ProfitLoss pl) => _table(
  headers: const ['Pos', 'Nominal'],
  rows: [
    ['Pendapatan', formatRupiah(pl.revenue)],
    ['Harga pokok penjualan (HPP)', formatRupiah(-pl.cogs)],
    ['Laba kotor', formatRupiah(pl.grossProfit)],
    ['Biaya operasional', formatRupiah(-pl.operating)],
    ['Laba bersih', formatRupiah(pl.netProfit)],
  ],
  rightCols: const {1},
  boldLast: true,
);

/// Grafik batang arus kas (pasangan batang masuk/keluar per minggu/bulan).
pw.Widget _flowChart(List<FlowBucket> flow, String inLabel, String outLabel) {
  final max = flow.fold(0, (m, b) => [m, b.income, b.expense].reduce((x, y) => x > y ? x : y));
  if (max == 0) return _empty('Belum ada pemasukan atau pengeluaran di periode ini.');
  final (top, _) = niceAxis(max);
  const h = 110.0;
  pw.Widget bar(int v, PdfColor c) =>
      pw.Container(width: 9, height: v == 0 ? 1 : h * v / top, color: v == 0 ? _line : c);
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Row(
        children: [
          _legend(_green, inLabel),
          pw.SizedBox(width: 12),
          _legend(_red, outLabel),
          pw.Spacer(),
          pw.Text('Skala maks ${formatAxis(top)}', style: const pw.TextStyle(fontSize: 8, color: _muted)),
        ],
      ),
      pw.SizedBox(height: 6),
      pw.Container(
        height: h,
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _line)),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
          children: [
            for (final b in flow)
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [bar(b.income, _green), pw.SizedBox(width: 2), bar(b.expense, _red)],
              ),
          ],
        ),
      ),
      pw.SizedBox(height: 4),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
        children: [
          for (final b in flow)
            pw.SizedBox(
              width: 40,
              child: pw.Text(
                b.sublabel.isEmpty ? b.label : '${b.label}\n${b.sublabel}',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 7, color: _muted),
              ),
            ),
        ],
      ),
    ],
  );
}

pw.Widget _legend(PdfColor c, String label) => pw.Row(
  children: [
    pw.Container(width: 8, height: 8, color: c),
    pw.SizedBox(width: 4),
    pw.Text(label, style: const pw.TextStyle(fontSize: 8)),
  ],
);

/// Tabel per kategori dengan batang porsi (grafik sederhana).
pw.Widget _categoryTable(List<CategoryTotal> list, PdfColor color) {
  if (list.isEmpty) return _empty('Tidak ada data.');
  return pw.Table(
    columnWidths: const {
      0: pw.FlexColumnWidth(3),
      1: pw.FlexColumnWidth(4),
      2: pw.FixedColumnWidth(44),
      3: pw.FixedColumnWidth(86),
    },
    border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
    children: [
      for (final c in list)
        pw.TableRow(
          verticalAlignment: pw.TableCellVerticalAlignment.middle,
          children: [
            pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 5), child: pw.Text(c.category.name)),
            // Batang porsi: bagian berwarna sebanding dengan persentase kategori.
            () {
              final filled = (c.share * 1000).round().clamp(20, 1000);
              return pw.Container(
                height: 7,
                decoration: pw.BoxDecoration(color: _soft, borderRadius: pw.BorderRadius.circular(4)),
                child: pw.Row(
                  children: [
                    pw.Expanded(
                      flex: filled,
                      child: pw.Container(
                        decoration: pw.BoxDecoration(color: color, borderRadius: pw.BorderRadius.circular(4)),
                      ),
                    ),
                    if (filled < 1000) pw.Expanded(flex: 1000 - filled, child: pw.SizedBox()),
                  ],
                ),
              );
            }(),
            pw.Text('${(c.share * 100).round()}%', textAlign: pw.TextAlign.right),
            pw.Text(formatRupiah(c.amount), textAlign: pw.TextAlign.right),
          ],
        ),
    ],
  );
}

pw.Widget _table({
  required List<String> headers,
  required List<List<String>> rows,
  Set<int> rightCols = const {},
  Map<int, pw.TableColumnWidth>? widths,
  bool boldLast = false,
}) => pw.TableHelper.fromTextArray(
  headers: headers,
  data: rows,
  border: null,
  headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: _ink),
  headerDecoration: const pw.BoxDecoration(color: _soft),
  headerAlignment: pw.Alignment.centerLeft,
  cellAlignment: pw.Alignment.centerLeft,
  cellStyle: const pw.TextStyle(fontSize: 8.5),
  cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
  rowDecoration: const pw.BoxDecoration(
    border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.5)),
  ),
  headerAlignments: {for (final i in rightCols) i: pw.Alignment.centerRight},
  cellAlignments: {for (final i in rightCols) i: pw.Alignment.centerRight},
  columnWidths: widths,
  textStyleBuilder: boldLast
      ? (col, data, row) => row == rows.length ? pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8.5) : null
      : null,
);
