# Ledgr

Aplikasi mobile laporan keuangan untuk **pribadi** dan **usaha (UMKM)**, dibuat dengan Flutter.
Tugas akhir MK Komputasi Seluler, Politeknik Negeri Lhokseumawe.

## Status

**Minggu 3: versi lengkap (v1.0.0).** Yang baru:

- **Backup & pulihkan ke cloud.** Masuk akun di Profil → *Backup & pulihkan cloud*. Data di-backup otomatis
  beberapa detik setelah berubah (dan saat Ledgr ditutup), atau tekan **Backup**. Ganti HP? Masuk akun yang sama
  lalu pilih **Pakai data cloud** / **Pulihkan**.
- **Data per akun.** Kalau HP dipakai bergantian, data akun A tidak akan tampil atau ikut terunggah ke akun B.
  Saat keluar akun ada pilihan: data tetap di HP, atau hapus dari HP (backup di cloud tetap aman).
- **Ekspor laporan PDF** (Statistik → ikon PDF, atau Profil): pilih Bulan ini / Bulan lalu / 3 bulan / Tahun ini,
  isinya ringkasan, laba rugi (buku Usaha), grafik arus kas, per kategori, saldo kantong, dan daftar transaksi.
  Bisa langsung dibagikan ke WhatsApp/Drive/email.
- **Kunci PIN 6 digit + sidik jari** (Profil → *Kunci PIN & sidik jari*). Terkunci lagi kalau Ledgr ditinggal
  (pilih Langsung / 30 detik / 1 menit / 5 menit). PIN disimpan dalam bentuk hash di penyimpanan aman HP.
- **Notifikasi** (Profil → *Pengingat & notifikasi*, atau ikon lonceng di Beranda): pengingat harian di jam
  pilihanmu, dan peringatan saat anggaran kategori terpakai 80% dan 100%.
- **Ikon aplikasi & layar pembuka** Ledgr sendiri.

Batasan yang perlu diketahui:
- Notifikasi dan sidik jari hanya ada di **APK Android**. Di Chrome keduanya tidak tersedia (ada pesannya).
- Backup bekerja seperti "foto": isi cloud disamakan dengan isi HP saat backup. Kalau dua HP memakai akun yang
  sama dan sama-sama mengubah data, backup terakhir yang menang.
- Lupa PIN tidak bisa dipulihkan; pilihannya menghapus data di HP lalu memulihkan dari backup akun.
- Foto struk masih **Soon**.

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
- **Akun & backup:** butuh internet. Silakan daftar dengan email kamu sendiri (tidak perlu verifikasi email).
  Setelah masuk, data di perangkat ikut tersimpan di akunmu dan bisa dipulihkan di perangkat lain.
- Pengguna Android paling gampang memasang **APK** yang dibagikan pemilik repo (izinkan "instal dari sumber
  tidak dikenal"). Bisa juga lewat kabel USB (USB debugging aktif) dengan `flutter run`.
  Versi iPhone belum tersedia (proyek ini belum punya folder `ios/`), jadi pengguna iPhone pakai Chrome di laptop saja.
- Nemu bug atau punya saran? Kabari pemilik repo, sertakan layar mana, apa yang dilakukan, dan screenshot.

## Perintah lain

```bash
flutter test                   # 158 test
flutter analyze
flutter build apk --release    # APK di build/app/outputs/flutter-apk/ (lihat catatan di bawah)
dart run build_runner build    # hanya kalau mengubah tabel di lib/data/local/database.dart
```

APK release ditandatangani dengan kunci milik pemilik repo yang dibaca dari `android/key.properties` (tidak ikut
repo). Kalau file itu tidak ada, `flutter build apk --release` tetap jalan dengan kunci debug.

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
  data/remote/              layanan akun (Supabase Auth) + backup cloud
  services/                 notifikasi lokal
  state/                    provider Riverpod (pengaturan, buku, akun, backup, notifikasi)
  shared/widgets/           komponen bersama + komponen form
  features/                 satu folder per fitur/layar
supabase/schema.sql         tabel cloud + Row Level Security
```

## Keamanan

`lib/core/config/supabase_config.dart` berisi **publishable key** Supabase. Kunci ini memang dirancang untuk
ada di aplikasi: semua tabel dilindungi Row Level Security, sehingga setiap akun hanya bisa membaca dan
mengubah datanya sendiri. Kunci rahasia (secret / service_role) tidak ada di repo ini.

## Teknologi

Flutter 3.47.9, Dart 3.13.7, flutter_riverpod, go_router, fl_chart, intl, drift (SQLite), supabase_flutter,
pdf + printing, flutter_local_notifications + timezone, local_auth, flutter_secure_storage, crypto.
Font Plus Jakarta Sans (SIL Open Font License). Daftar aset di `docs/asset_log.md`.
