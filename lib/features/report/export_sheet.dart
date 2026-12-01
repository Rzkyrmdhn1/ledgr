import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../core/theme/app_theme.dart';
import '../../state/providers.dart';
import 'pdf_report.dart';
import 'report_data.dart';

/// Cara membagikan file PDF. Default: lembar bagikan Android (WhatsApp, email,
/// Drive, simpan ke file) lewat package printing. Di test diganti versi palsu.
typedef PdfSharer = Future<void> Function(Uint8List bytes, String fileName);

final pdfSharerProvider = Provider<PdfSharer>(
  (ref) =>
      (bytes, name) => Printing.sharePdf(bytes: bytes, filename: name, subject: 'Laporan keuangan Ledgr'),
);

/// Membuat PDF buku aktif untuk [period] lalu membukanya di lembar bagikan.
/// Mengembalikan data laporan yang dicetak (dipakai test).
Future<ReportData> exportReport(WidgetRef ref, ReportPeriod period) async {
  final now = ref.read(clockProvider)();
  final data = ReportData.build(ref.read(ledgerProvider), ReportRange.of(period, now), now);
  final bytes = await buildReportPdf(data, await ReportAssets.load());
  await ref.read(pdfSharerProvider)(bytes, data.fileName);
  return data;
}

/// Lembar bawah "Ekspor laporan PDF": pilih periode lalu bagikan.
Future<void> showExportSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => const _ExportSheet(),
);

class _ExportSheet extends ConsumerStatefulWidget {
  const _ExportSheet();

  @override
  ConsumerState<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<_ExportSheet> {
  ReportPeriod _period = ReportPeriod.thisMonth;
  bool _busy = false;
  String? _error;

  Future<void> _export() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await exportReport(ref, _period);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Laporan ${data.range.label} siap dibagikan')));
    } catch (e) {
      if (mounted) setState(() => _error = 'Gagal membuat PDF. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(ledgerProvider.select((l) => l.book));
    final today = ref.watch(clockProvider)();
    // Bisa digulir supaya tidak terpotong di layar kecil / huruf besar.
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ekspor laporan PDF', style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(
              'Buku ${book.name} · ringkasan, grafik, per kategori, dan daftar transaksi',
              style: TextStyle(color: context.ledgr.muted, fontSize: 12.5),
            ),
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              children: [
                for (final p in ReportPeriod.values)
                  ChoiceChip(
                    key: Key('period_${p.name}'),
                    label: Text(reportPeriodLabel(p)),
                    selected: _period == p,
                    onSelected: _busy ? null : (_) => setState(() => _period = p),
                  ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            Text(
              'Periode: ${ReportRange.of(_period, today).label}',
              key: const Key('export_range'),
              style: TextStyle(color: context.ledgr.muted),
            ),
            if (_error != null) ...[
              const SizedBox(height: Gap.sm),
              Text(
                _error!,
                style: TextStyle(color: context.ledgr.expense, fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: Gap.lg),
            FilledButton.icon(
              key: const Key('export_go'),
              onPressed: _busy ? null : _export,
              style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 52)),
              icon: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Icon(Icons.ios_share_rounded),
              label: Text(_busy ? 'Menyiapkan PDF...' : 'Buat & bagikan PDF'),
            ),
          ],
        ),
      ),
    );
  }
}
