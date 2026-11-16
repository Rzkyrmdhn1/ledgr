# Ledgr

Aplikasi mobile laporan keuangan untuk **pribadi** dan **usaha (UMKM)**, dibuat dengan Flutter.
Tugas akhir MK Komputasi Seluler, Politeknik Negeri Lhokseumawe.

## Status

**Minggu 1: prototype + frontend dasar.** Semua layar utama bisa dibuka dan dicoba dengan data contoh.
Data masih disimpan di memori, jadi hilang saat aplikasi ditutup. Penyimpanan lokal (drift) dan backend
Supabase dikerjakan di minggu 2.

## Menjalankan

```bash
flutter pub get
flutter run -d chrome          # pratinjau cepat
flutter run                    # di HP Android (USB debugging aktif)
flutter test                   # 62 test
flutter build apk --debug      # APK di build/app/outputs/flutter-apk/
```

Opsi demo: `--dart-define=LEDGR_SKIP_ONBOARDING=true` langsung masuk beranda dengan data contoh.

## Struktur `lib/`

```
lib/
  main.dart                 titik masuk, kunci orientasi portrait
  app/                      MaterialApp, router (go_router), kerangka tab bawah
  core/theme/               palet Color Hunt, tema terang/gelap, ikon
  core/utils/               format Rupiah, keypad nominal, format tanggal
  data/                     model, data contoh, perhitungan keuangan
  state/                    provider Riverpod (pengaturan & buku)
  shared/widgets/           komponen bersama
  features/                 satu folder per fitur/layar
```

## Teknologi

Flutter 3.47.9, Dart 3.13.7, flutter_riverpod, go_router, fl_chart, intl.
Font Plus Jakarta Sans (SIL Open Font License). Daftar aset di `docs/asset_log.md`.
