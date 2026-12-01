# Log aset dan sumber desain

Semua aset gratis (requirement N07 / bagian 5.1, budget Rp0).

| Aset | Sumber | Lisensi | Dipakai di | Tanggal |
|---|---|---|---|---|
| Font Plus Jakarta Sans (Regular, Medium, SemiBold, Bold, ExtraBold) | https://github.com/tokotype/PlusJakartaSans (folder `fonts/ttf`) | SIL Open Font License 1.1 (salinan: `assets/fonts/OFL.txt`) | Seluruh teks aplikasi | 16 Nov 2026 |
| 8 tema warna: Teal Night #222831 #393E46 #00ADB5 #EEEEEE · Neon Pop #08D9D6 #252A34 #FF2E63 #EAEAEA · Sunset Grape #F9ED69 #F08A5D #B83B5E #6A2C70 · Ocean Blue #1B262C #0F4C75 #3282B8 #BBE1FA · Coral Sunset #2D4059 #EA5455 #F07B3F #FFD460 · Lavender Dream #F4EEFF #DCD6F7 #A6B1E1 #424874 · Candy Pop #364F6B #3FC1C9 #F5F5F5 #FC5185 · Tropical #00B8A9 #F8F3D4 #F6416C #FFDE7D | Mengacu ke format palet Color Hunt (colorhunt.co). Tautan per palet ada di `palettes.dart` (`sourceUrl`). | Kode warna (bukan aset berhak cipta) | `lib/core/theme/palettes.dart`, ikon sementara | 16 Nov 2026 |
| Ikon UI | Material Icons (bawaan Flutter) | Apache 2.0 | Semua layar | 16 Nov 2026 |
| Ikon aplikasi sementara (huruf "L") | Dibuat dengan kode (vector drawable Android) | Milik proyek | Diganti 1 Des 2026 (file lama di `_sampah/` luar repo) | 16 Nov 2026 |
| Ikon aplikasi Ledgr (huruf "L" + tiga batang grafik) | Dibuat oleh tim (file asli `desain/ikon/2.png` di luar repo). Salinan di repo dienkode ulang tanpa metadata. | Milik proyek | `assets/icon/`, ikon launcher, layar pembuka, logo di aplikasi dan PDF | 1 Des 2026 |
| Ikon notifikasi (siluet "L" + batang) | Dibuat dengan kode (vector drawable `ic_stat_ledgr.xml`) | Milik proyek | Notifikasi Android | 1 Des 2026 |

Catatan:
- Nama palet ("Teal Night", dll.) diberikan oleh proyek ini. Di Color Hunt palet hanya diidentifikasi dengan kode warnanya.
- **Belum terverifikasi**: halaman `colorhunt.co/palette/<kode>` menampilkan judul untuk kode apa pun (termasuk kode
  karangan), jadi keberadaan 8 palet ini di koleksi Color Hunt belum bisa dipastikan secara otomatis. Perlu dicek manual
  dengan membuka tautannya di browser. Kode warna tetap sah dipakai karena palet warna bukan aset berlisensi.
- UI kit Figma belum dipakai sebagai aset. Tampilan dibangun ulang dengan kode. Kalau nanti satu kit dijadikan acuan,
  lisensinya dicatat di sini.
- Ikon aplikasi final dipasang 1 Des 2026 dengan `flutter_launcher_icons` dan `flutter_native_splash`.
