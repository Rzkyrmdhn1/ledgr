# Ledgr

Aplikasi mobile laporan keuangan untuk **pribadi** dan **usaha (UMKM)**, dibuat dengan Flutter.
Tugas akhir MK Komputasi Seluler, Politeknik Negeri Lhokseumawe.

## Status

**Minggu 2: data tersimpan + akun.** Versi sekarang (v0.2.0):

- **Data tidak hilang lagi.** Transaksi, kantong, kategori, anggaran, target, utang, dan pengaturan tema
  disimpan di database lokal (SQLite) di HP/browser.
- **Kelola data sendiri:** tambah, ubah, dan hapus kantong, kategori, anggaran, target tabungan (plus
  tambah/ambil tabungan), dan utang-piutang. Ketuk kartunya untuk mengubah.
- **Akun opsional:** daftar/masuk/keluar di Profil → *Masuk / daftar akun*. Tanpa akun pun aplikasi bisa
  dipakai penuh (mode tamu).

Perbaikan dari masukan teman-teman yang sudah mencoba (makasih!):

- Hapus transaksi di Riwayat sekarang **minta konfirmasi dulu**, jadi tidak terhapus karena tidak sengaja tergeser.
- **Tahan** satu transaksi di Riwayat untuk menu cepat (detail, edit, ubah catatan/kategori, pindah kantong,
  duplikat, salin nominal, hapus). Sambil menahan, geser jari ke pilihan lalu lepas.
- **Saldo tidak bisa minus lagi**: transfer atau pengeluaran yang melebihi saldo kantong ditolak, dengan
  peringatan langsung saat mengetik.
- Grafik **Arus kas**: angka sumbu bulat tanpa koma, label minggu "M1" plus tanggal "1-7 Nov", batang
  beranimasi, dan bisa diketuk untuk melihat nominal persisnya.

Masih **Soon** (minggu 3): backup & sinkron data ke cloud, ekspor PDF, kunci PIN/sidik jari, pengingat harian.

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

Sudah pernah clone sebelumnya? Ambil versi terbaru dengan:

```bash
cd ledgr
git pull
flutter pub get
flutter run -d chrome
```

Catatan:
- Ledgr didesain untuk layar HP portrait. Di Chrome, perkecil jendela atau buka DevTools (F12), lalu aktifkan
  mode perangkat (Ctrl+Shift+M / Cmd+Shift+M) supaya tampilannya pas.
- **Soal data di Chrome:** data tetap ada saat aplikasi di-restart (tekan **R** di terminal) atau halaman
  di-refresh. Tapi Chrome yang dibuka oleh `flutter run -d chrome` memakai profil sementara, jadi kalau
  `flutter run` dihentikan lalu dijalankan lagi, aplikasi bisa mulai kosong lagi. Itu normal. Di HP Android
  data tetap tersimpan walau aplikasi ditutup.
- **Akun:** butuh internet. Silakan daftar dengan email kamu sendiri (tidak perlu verifikasi email). Untuk saat
  ini akun baru dipakai untuk masuk/keluar; data transaksi masih tersimpan di perangkat dan belum dikirim ke
  cloud (fitur backup menyusul di minggu 3).
- Pengguna Android bisa menjalankan di HP lewat kabel USB (USB debugging aktif) dengan `flutter run`.
  Versi iPhone belum tersedia (proyek ini belum punya folder `ios/`), jadi pengguna iPhone pakai Chrome di laptop saja.
- Nemu bug atau punya saran? Kabari pemilik repo, sertakan layar mana, apa yang dilakukan, dan screenshot.

## Perintah lain

```bash
flutter test                   # 112 test
flutter analyze
flutter build apk --debug      # APK di build/app/outputs/flutter-apk/
dart run build_runner build    # hanya kalau mengubah tabel di lib/data/local/database.dart
```

## Struktur `lib/`

```
lib/
  main.dart                 titik masuk: buka database lokal + mulai Supabase
  app/                      MaterialApp, router (go_router), kerangka tab bawah
  core/config/              alamat Supabase + publishable key
  core/theme/               palet Color Hunt, tema terang/gelap, ikon
  core/utils/               format Rupiah, skala grafik, keypad nominal, format tanggal
  data/                     model, data contoh, perhitungan keuangan
  data/local/               database SQLite (drift) + repository penyimpanan
  data/remote/              layanan akun (Supabase Auth)
  state/                    provider Riverpod (pengaturan, buku, akun)
  shared/widgets/           komponen bersama + komponen form
  features/                 satu folder per fitur/layar
supabase/schema.sql         tabel cloud + Row Level Security
```

## Keamanan

`lib/core/config/supabase_config.dart` berisi **publishable key** Supabase. Kunci ini memang dirancang untuk
ada di aplikasi: semua tabel dilindungi Row Level Security, sehingga setiap akun hanya bisa membaca dan
mengubah datanya sendiri. Kunci rahasia (secret / service_role) tidak ada di repo ini.

## Teknologi

Flutter 3.47.9, Dart 3.13.7, flutter_riverpod, go_router, fl_chart, intl, drift (SQLite), supabase_flutter.
Font Plus Jakarta Sans (SIL Open Font License). Daftar aset di `docs/asset_log.md`.
