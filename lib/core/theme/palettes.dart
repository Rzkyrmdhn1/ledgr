import 'package:flutter/material.dart';

/// Pilihan tema warna Ledgr (8 palet). User memilih lewat Profil > Tampilan > Tema warna.
///
/// [swatches] = 4 warna dasar palet, mengacu ke format palet Color Hunt (colorhunt.co).
/// Warna lain (latar mode terang/gelap, aksen versi terang) adalah turunan supaya
/// kontras teks tetap terbaca; turunan ditandai komentar "turunan".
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

const LedgrPalette kOceanBlue = LedgrPalette(
  id: 'ocean_blue',
  name: 'Ocean Blue',
  sourceUrl: 'https://colorhunt.co/palette/1b262c0f4c753282b8bbe1fa',
  swatches: [Color(0xFF1B262C), Color(0xFF0F4C75), Color(0xFF3282B8), Color(0xFFBBE1FA)],
  primary: Color(0xFF3282B8),
  primaryOnLight: Color(0xFF0F4C75),
  secondary: Color(0xFFBBE1FA),
  darkBackground: Color(0xFF121A1F), // turunan dari #1B262C
  darkSurface: Color(0xFF1B262C),
  lightBackground: Color(0xFFF3F8FC), // turunan dari #BBE1FA
  cardGradient: [Color(0xFF3282B8), Color(0xFF0F4C75)],
);

const LedgrPalette kCoralSunset = LedgrPalette(
  id: 'coral_sunset',
  name: 'Coral Sunset',
  sourceUrl: 'https://colorhunt.co/palette/2d4059ea5455f07b3fffd460',
  swatches: [Color(0xFF2D4059), Color(0xFFEA5455), Color(0xFFF07B3F), Color(0xFFFFD460)],
  primary: Color(0xFFF07B3F),
  primaryOnLight: Color(0xFFD9443F), // turunan dari #EA5455
  secondary: Color(0xFFFFD460),
  darkBackground: Color(0xFF1E2A3D), // turunan dari #2D4059
  darkSurface: Color(0xFF2D4059),
  lightBackground: Color(0xFFFFF8F0), // turunan: krem hangat
  cardGradient: [Color(0xFFEA5455), Color(0xFFF07B3F)],
);

const LedgrPalette kLavenderDream = LedgrPalette(
  id: 'lavender_dream',
  name: 'Lavender Dream',
  sourceUrl: 'https://colorhunt.co/palette/f4eeffdcd6f7a6b1e1424874',
  swatches: [Color(0xFFF4EEFF), Color(0xFFDCD6F7), Color(0xFFA6B1E1), Color(0xFF424874)],
  primary: Color(0xFFA6B1E1),
  primaryOnLight: Color(0xFF424874),
  secondary: Color(0xFFDCD6F7),
  darkBackground: Color(0xFF1C1E33), // turunan dari #424874
  darkSurface: Color(0xFF2A2D4A), // turunan
  lightBackground: Color(0xFFF4EEFF),
  cardGradient: [Color(0xFF7A84C9), Color(0xFF424874)], // #7A84C9 turunan (antara #A6B1E1 dan #424874)
);

const LedgrPalette kCandyPop = LedgrPalette(
  id: 'candy_pop',
  name: 'Candy Pop',
  sourceUrl: 'https://colorhunt.co/palette/364f6b3fc1c9f5f5f5fc5185',
  swatches: [Color(0xFF364F6B), Color(0xFF3FC1C9), Color(0xFFF5F5F5), Color(0xFFFC5185)],
  primary: Color(0xFFFC5185),
  primaryOnLight: Color(0xFFE63E73), // turunan
  secondary: Color(0xFF3FC1C9),
  darkBackground: Color(0xFF1F2D3D), // turunan dari #364F6B
  darkSurface: Color(0xFF2B3F56), // turunan
  lightBackground: Color(0xFFF5F5F5),
  cardGradient: [Color(0xFFFC5185), Color(0xFF364F6B)],
);

const LedgrPalette kTropical = LedgrPalette(
  id: 'tropical',
  name: 'Tropical',
  sourceUrl: 'https://colorhunt.co/palette/00b8a9f8f3d4f6416cffde7d',
  swatches: [Color(0xFF00B8A9), Color(0xFFF8F3D4), Color(0xFFF6416C), Color(0xFFFFDE7D)],
  primary: Color(0xFF00B8A9),
  primaryOnLight: Color(0xFF008F84), // turunan
  secondary: Color(0xFFFFDE7D),
  darkBackground: Color(0xFF13201F), // turunan
  darkSurface: Color(0xFF1E302E), // turunan
  lightBackground: Color(0xFFF8F3D4),
  cardGradient: [Color(0xFF00B8A9), Color(0xFFF6416C)],
);

const List<LedgrPalette> kPalettes = [
  kTealNight,
  kNeonPop,
  kSunsetGrape,
  kOceanBlue,
  kCoralSunset,
  kLavenderDream,
  kCandyPop,
  kTropical,
];

LedgrPalette paletteById(String id) => kPalettes.firstWhere((p) => p.id == id, orElse: () => kTealNight);
