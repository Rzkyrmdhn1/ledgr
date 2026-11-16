import 'package:flutter/material.dart';

import 'palettes.dart';

/// Jarak standar (kelipatan 4) supaya tata letak konsisten.
class Gap {
  const Gap._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Radius sudut. Gaya Gen Z memakai sudut besar dan membulat.
class Radii {
  const Radii._();
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double pill = 999;
}

/// Warna tambahan khusus Ledgr yang tidak ada di [ColorScheme].
/// Diakses lewat `context.ledgr`.
@immutable
class LedgrColors extends ThemeExtension<LedgrColors> {
  const LedgrColors({
    required this.income,
    required this.expense,
    required this.transfer,
    required this.warning,
    required this.muted,
    required this.card,
    required this.cardBorder,
    required this.cardGradient,
    required this.palette,
  });

  final Color income;
  final Color expense;
  final Color transfer;
  final Color warning;

  /// Teks sekunder (keterangan, tanggal).
  final Color muted;
  final Color card;
  final Color cardBorder;
  final List<Color> cardGradient;
  final LedgrPalette palette;

  @override
  LedgrColors copyWith({LedgrPalette? palette}) => LedgrColors(
    income: income,
    expense: expense,
    transfer: transfer,
    warning: warning,
    muted: muted,
    card: card,
    cardBorder: cardBorder,
    cardGradient: cardGradient,
    palette: palette ?? this.palette,
  );

  @override
  LedgrColors lerp(ThemeExtension<LedgrColors>? other, double t) {
    if (other is! LedgrColors) return this;
    return LedgrColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      transfer: Color.lerp(transfer, other.transfer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      cardGradient: t < 0.5 ? cardGradient : other.cardGradient,
      palette: t < 0.5 ? palette : other.palette,
    );
  }
}

extension LedgrThemeX on BuildContext {
  LedgrColors get ledgr => Theme.of(this).extension<LedgrColors>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}

/// Teks yang dipakai untuk nominal: angka tabular supaya rata kanan rapi.
const List<FontFeature> kTabular = [FontFeature.tabularFigures()];

const String kFontFamily = 'PlusJakartaSans';

/// Membangun [ThemeData] dari palet + terang/gelap.
ThemeData buildTheme(LedgrPalette p, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final primary = dark ? p.primary : p.primaryOnLight;
  final background = dark ? p.darkBackground : p.lightBackground;
  final surface = dark ? p.darkSurface : Colors.white;
  final onSurface = dark ? const Color(0xFFF2F2F4) : const Color(0xFF16181D);
  final onPrimary = ThemeData.estimateBrightnessForColor(primary) == Brightness.dark ? Colors.white : Colors.black;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: primary,
    onPrimary: onPrimary,
    secondary: p.secondary,
    onSecondary: ThemeData.estimateBrightnessForColor(p.secondary) == Brightness.dark ? Colors.white : Colors.black,
    error: const Color(0xFFE5484D),
    onError: Colors.white,
    surface: surface,
    onSurface: onSurface,
    surfaceContainerHighest: dark ? const Color(0xFF2E333B) : const Color(0xFFEDEFF2),
    outline: dark ? const Color(0xFF3A3F48) : const Color(0xFFDCDFE4),
  );

  final muted = dark ? const Color(0xFF9AA0AA) : const Color(0xFF6B7280);
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: kFontFamily,
    scaffoldBackgroundColor: background,
  );

  final text = base.textTheme
      .apply(bodyColor: onSurface, displayColor: onSurface)
      .copyWith(
        headlineLarge: base.textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w800),
        headlineMedium: base.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      );

  return base.copyWith(
    textTheme: text.apply(bodyColor: onSurface, displayColor: onSurface),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: kFontFamily, fontSize: 20, fontWeight: FontWeight.w700, color: onSurface),
      iconTheme: IconThemeData(color: onSurface),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: const TextStyle(fontFamily: kFontFamily, fontSize: 16, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        textStyle: const TextStyle(fontFamily: kFontFamily, fontSize: 15, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF2A2F37) : const Color(0xFFF1F3F5),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.md), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        borderSide: BorderSide(color: primary, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: TextStyle(color: muted),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.pill)),
      side: BorderSide(color: scheme.outline),
      labelStyle: TextStyle(fontFamily: kFontFamily, color: onSurface, fontWeight: FontWeight.w600),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.sm)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outline, thickness: 1, space: 1),
    extensions: [
      LedgrColors(
        income: dark ? const Color(0xFF3DDC97) : const Color(0xFF12A150),
        expense: dark ? const Color(0xFFFF6B81) : const Color(0xFFE5484D),
        transfer: dark ? const Color(0xFF7AB8FF) : const Color(0xFF2F6FDB),
        warning: const Color(0xFFF5A524),
        muted: muted,
        card: surface,
        cardBorder: scheme.outline,
        cardGradient: p.cardGradient,
        palette: p,
      ),
    ],
  );
}
