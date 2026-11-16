import 'package:flutter/material.dart';

/// Tiga kandidat palet dari Color Hunt (colorhunt.co). User memilih salah satu
/// lewat Profil > Tampilan, jadi bisa dibandingkan langsung di aplikasi.
///
/// [swatches] = 4 warna asli dari Color Hunt (urut seperti di situsnya).
/// Warna lain (latar mode terang, dsb.) adalah turunan supaya kontras teks
/// tetap terbaca; turunan ditandai komentar "turunan".
class LedgrPalette {
  const LedgrPalette({
    required this.id,
    required this.name,
    required this.sourceUrl,
    required this.swatches,
    required this.primary,
    required this.primaryOnLight,
    required this.secondary,
    required this.darkBackground,
    required this.darkSurface,
    required this.lightBackground,
    required this.cardGradient,
  });

  final String id;
  final String name;
  final String sourceUrl;
  final List<Color> swatches;

  /// Warna aksen utama (tombol, FAB, highlight) di mode gelap.
  final Color primary;

  /// Aksen versi lebih gelap untuk mode terang (kontras di atas putih).
  final Color primaryOnLight;
  final Color secondary;
  final Color darkBackground;
  final Color darkSurface;
  final Color lightBackground;

  /// Gradien kartu saldo di beranda.
  final List<Color> cardGradient;
}

const LedgrPalette kTealNight = LedgrPalette(
  id: 'teal_night',
  name: 'Teal Night',
  sourceUrl: 'https://colorhunt.co/palette/222831393e4600adb5eeeeee',
  swatches: [Color(0xFF222831), Color(0xFF393E46), Color(0xFF00ADB5), Color(0xFFEEEEEE)],
  primary: Color(0xFF00ADB5),
  primaryOnLight: Color(0xFF00838A), // turunan: teal digelapkan
  secondary: Color(0xFF393E46),
  darkBackground: Color(0xFF1A1E24), // turunan: #222831 sedikit digelapkan
  darkSurface: Color(0xFF222831),
  lightBackground: Color(0xFFF4F6F7), // turunan: dari #EEEEEE
  cardGradient: [Color(0xFF00ADB5), Color(0xFF393E46)],
);

const LedgrPalette kNeonPop = LedgrPalette(
  id: 'neon_pop',
  name: 'Neon Pop',
  sourceUrl: 'https://colorhunt.co/palette/08d9d6252a34ff2e63eaeaea',
  swatches: [Color(0xFF08D9D6), Color(0xFF252A34), Color(0xFFFF2E63), Color(0xFFEAEAEA)],
  primary: Color(0xFFFF2E63),
  primaryOnLight: Color(0xFFE0174D), // turunan
  secondary: Color(0xFF08D9D6),
  darkBackground: Color(0xFF1B1F27), // turunan dari #252A34
  darkSurface: Color(0xFF252A34),
  lightBackground: Color(0xFFF3F3F5), // turunan dari #EAEAEA
  cardGradient: [Color(0xFFFF2E63), Color(0xFF7B2FF7)],
);

const LedgrPalette kSunsetGrape = LedgrPalette(
  id: 'sunset_grape',
  name: 'Sunset Grape',
  sourceUrl: 'https://colorhunt.co/palette/f9ed69f08a5db83b5e6a2c70',
  swatches: [Color(0xFFF9ED69), Color(0xFFF08A5D), Color(0xFFB83B5E), Color(0xFF6A2C70)],
  primary: Color(0xFFF08A5D),
  primaryOnLight: Color(0xFFB83B5E),
  secondary: Color(0xFF6A2C70),
  darkBackground: Color(0xFF1C1220), // turunan: ungu sangat gelap dari #6A2C70
  darkSurface: Color(0xFF2A1A2F), // turunan
  lightBackground: Color(0xFFFBF7F4), // turunan: krem hangat
  cardGradient: [Color(0xFFB83B5E), Color(0xFF6A2C70)],
);

const List<LedgrPalette> kPalettes = [kTealNight, kNeonPop, kSunsetGrape];

LedgrPalette paletteById(String id) => kPalettes.firstWhere((p) => p.id == id, orElse: () => kTealNight);
