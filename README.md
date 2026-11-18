# Ledgr

Aplikasi mobile laporan keuangan untuk **pribadi** dan **usaha (UMKM)**, dibuat dengan Flutter.
Tugas akhir MK Komputasi Seluler, Politeknik Negeri Lhokseumawe.

## Status

**Minggu 1: prototype + frontend dasar.** Semua layar utama bisa dibuka dan dicoba dengan data contoh.
Data masih disimpan di memori, jadi hilang saat aplikasi ditutup. Penyimpanan lokal (drift) dan backend
Supabase dikerjakan di minggu 2.

## Cara mencoba di laptop sendiri

Bisa di Windows, macOS, maupun Linux. HP tidak wajib karena aplikasi bisa dibuka di Chrome.

1. Install Flutter (versi stable) dengan mengikuti panduan resmi: https://docs.flutter.dev/get-started/install
   Cek hasilnya dengan `flutter doctor`. Untuk mencoba di Chrome cukup baris **Flutter** dan **Chrome** yang centang.
2. Clone repo ini lalu jalankan:

   ```bash
   git clone https://github.com/Rzkyrmdhn1/ledgr.git
   cd ledgr
   flutter pub get
   flutter run -d chrome
   ```

   Run pertama memakan waktu sekitar 1 menit untuk kompilasi.
3. Mau langsung masuk beranda dengan data contoh (melewati onboarding)?

   ```bash
   flutter run -d chrome --dart-define=LEDGR_SKIP_ONBOARDING=true
   ```

Catatan:
- Ledgr didesain untuk layar HP portrait. Di Chrome, perkecil jendela atau buka DevTools (F12), lalu aktifkan mode perangkat (Ctrl+Shift+M / Cmd+Shift+M) supaya tampilannya pas.
- Data masih disimpan di memori, jadi hilang saat halaman di-refresh atau aplikasi ditutup.
- Pengguna Android bisa menjalankan di HP lewat kabel USB (USB debugging aktif) dengan `flutter run`.
  Versi iPhone belum tersedia (proyek ini belum punya folder `ios/`), jadi pengguna iPhone pakai Chrome di laptop saja.

## Perintah lain

```bash
flutter test                   # 64 test
flutter analyze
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
