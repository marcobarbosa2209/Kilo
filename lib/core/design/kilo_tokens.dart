// GENERATED CODE - DO NOT MODIFY BY HAND
// Source: design/tokens.json (Kilo v1).
// Regenerate: fvm dart run tool/kilo/gen_tokens.dart
// ignore_for_file: constant_identifier_names

import 'package:flutter/painting.dart';
import 'package:flutter/material.dart' show ThemeExtension;

/// Colour primitives. Screens never use these directly.
abstract final class KiloPrimitives {
  static const grey0 = Color(0xFFFFFFFF);
  static const grey50 = Color(0xFFF5F6F8);
  static const grey100 = Color(0xFFECEEF2);
  static const grey200 = Color(0xFFDFE2E8);
  static const grey300 = Color(0xFFC8CDD6);
  static const grey400 = Color(0xFF9BA3B1);
  static const grey500 = Color(0xFF808897);
  static const grey600 = Color(0xFF666E7D);
  static const grey700 = Color(0xFF565E6D);
  static const grey800 = Color(0xFF3D4452);
  static const grey850 = Color(0xFF262B35);
  static const grey900 = Color(0xFF1A1E26);
  static const grey950 = Color(0xFF12151B);
  static const grey1000 = Color(0xFF0B0D11);
  static const blue50 = Color(0xFFEEF2FF);
  static const blue100 = Color(0xFFDDE5FF);
  static const blue200 = Color(0xFFBDCBFF);
  static const blue300 = Color(0xFF94ABFF);
  static const blue400 = Color(0xFF6380F6);
  static const blue500 = Color(0xFF4368F0);
  static const blue600 = Color(0xFF2449DE);
  static const blue700 = Color(0xFF1B39B6);
  static const blue800 = Color(0xFF162D8A);
  static const blue900 = Color(0xFF11205F);
  static const blue950 = Color(0xFF0B1338);
  static const red50 = Color(0xFFFDECE8);
  static const red400 = Color(0xFFFF8068);
  static const red600 = Color(0xFFC4321C);
  static const red950 = Color(0xFF34140E);
}

/// Semantic colours, light and dark, exposed as a ThemeExtension.
/// Read them with `context.k` (see kilo_theme.dart).
class KiloColors extends ThemeExtension<KiloColors> {
  final Color bg;
  final Color bgSunken;
  final Color bgRaised;
  final Color line;
  final Color lineControl;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color accent;
  final Color accentPress;
  final Color onAccent;
  final Color accentSoft;
  final Color accentInk;
  final Color over;
  final Color onOver;
  final Color overSoft;
  final Color macroCarbs;
  final Color macroProtein;
  final Color macroFat;
  final Color track;
  final Color scrim;
  final Color focus;

  const KiloColors({
    required this.bg,
    required this.bgSunken,
    required this.bgRaised,
    required this.line,
    required this.lineControl,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.accent,
    required this.accentPress,
    required this.onAccent,
    required this.accentSoft,
    required this.accentInk,
    required this.over,
    required this.onOver,
    required this.overSoft,
    required this.macroCarbs,
    required this.macroProtein,
    required this.macroFat,
    required this.track,
    required this.scrim,
    required this.focus,
  });

  static const light = KiloColors(
    bg: Color(0xFFFFFFFF),
    bgSunken: Color(0xFFF5F6F8),
    bgRaised: Color(0xFFFFFFFF),
    line: Color(0xFFDFE2E8),
    lineControl: Color(0xFF808897),
    ink: Color(0xFF0B0D11),
    ink2: Color(0xFF565E6D),
    ink3: Color(0xFF666E7D),
    accent: Color(0xFF2449DE),
    accentPress: Color(0xFF1B39B6),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFEEF2FF),
    accentInk: Color(0xFF2449DE),
    over: Color(0xFFC4321C),
    onOver: Color(0xFFFFFFFF),
    overSoft: Color(0xFFFDECE8),
    macroCarbs: Color(0xFF6380F6),
    macroProtein: Color(0xFF2449DE),
    macroFat: Color(0xFF11205F),
    track: Color(0xFFECEEF2),
    scrim: Color.fromRGBO(11, 13, 17, 0.4),
    focus: Color(0xFF2449DE),
  );

  static const dark = KiloColors(
    bg: Color(0xFF0B0D11),
    bgSunken: Color(0xFF12151B),
    bgRaised: Color(0xFF1A1E26),
    line: Color(0xFF262B35),
    lineControl: Color(0xFF666E7D),
    ink: Color(0xFFF5F6F8),
    ink2: Color(0xFF9BA3B1),
    ink3: Color(0xFF808897),
    accent: Color(0xFF6380F6),
    accentPress: Color(0xFF94ABFF),
    onAccent: Color(0xFF0B0D11),
    accentSoft: Color(0xFF0B1338),
    accentInk: Color(0xFF94ABFF),
    over: Color(0xFFFF8068),
    onOver: Color(0xFF0B0D11),
    overSoft: Color(0xFF34140E),
    macroCarbs: Color(0xFFDDE5FF),
    macroProtein: Color(0xFF94ABFF),
    macroFat: Color(0xFF4368F0),
    track: Color(0xFF262B35),
    scrim: Color.fromRGBO(0, 0, 0, 0.6),
    focus: Color(0xFF94ABFF),
  );

  @override
  KiloColors copyWith() => this;

  @override
  KiloColors lerp(covariant KiloColors? other, double t) {
    if (other == null) return this;
    return KiloColors(
      bg: Color.lerp(bg, other.bg, t)!,
      bgSunken: Color.lerp(bgSunken, other.bgSunken, t)!,
      bgRaised: Color.lerp(bgRaised, other.bgRaised, t)!,
      line: Color.lerp(line, other.line, t)!,
      lineControl: Color.lerp(lineControl, other.lineControl, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      ink2: Color.lerp(ink2, other.ink2, t)!,
      ink3: Color.lerp(ink3, other.ink3, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentPress: Color.lerp(accentPress, other.accentPress, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accentInk: Color.lerp(accentInk, other.accentInk, t)!,
      over: Color.lerp(over, other.over, t)!,
      onOver: Color.lerp(onOver, other.onOver, t)!,
      overSoft: Color.lerp(overSoft, other.overSoft, t)!,
      macroCarbs: Color.lerp(macroCarbs, other.macroCarbs, t)!,
      macroProtein: Color.lerp(macroProtein, other.macroProtein, t)!,
      macroFat: Color.lerp(macroFat, other.macroFat, t)!,
      track: Color.lerp(track, other.track, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      focus: Color.lerp(focus, other.focus, t)!,
    );
  }
}

/// Spacing on a 4 px base.
abstract final class KSpace {
  static const double s1 = 4.0;
  static const double s2 = 8.0;
  static const double s3 = 12.0;
  static const double s4 = 16.0;
  static const double s5 = 20.0;
  static const double s6 = 24.0;
  static const double s8 = 32.0;
  static const double s10 = 40.0;
  static const double s12 = 48.0;
  static const double s16 = 64.0;
}

/// Corner radii by role.
abstract final class KRadius {
  static const double xs = 6.0;
  static const double sm = 10.0;
  static const double md = 14.0;
  static const double lg = 20.0;
  static const double xl = 28.0;
  static const double full = 999.0;
}

/// Fixed sizes: tap target, controls, tab bar.
abstract final class KSize {
  static const double tapMin = 44.0;
  static const double controlH = 52.0;
  static const double controlHSm = 40.0;
  static const double tabbarH = 64.0;
  static const double ringStroke = 12.0;
  static const double barH = 6.0;
  static const double hairline = 1.0;
}

/// The two shadows: under a sheet, and under the add button.
abstract final class KShadows {
  static const shadowFloatLight = <BoxShadow>[
    BoxShadow(
      color: Color.fromRGBO(11, 13, 17, 0.12),
      offset: Offset(0.0, 8.0),
      blurRadius: 24.0,
      spreadRadius: 0.0,
    ),
    BoxShadow(
      color: Color.fromRGBO(11, 13, 17, 0.08),
      offset: Offset(0.0, 1.0),
      blurRadius: 2.0,
      spreadRadius: 0.0,
    ),
  ];
  static const shadowFloatDark = <BoxShadow>[
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.5),
      offset: Offset(0.0, 8.0),
      blurRadius: 24.0,
      spreadRadius: 0.0,
    ),
    BoxShadow(
      color: Color.fromRGBO(255, 255, 255, 0.06),
      offset: Offset(0.0, 0.0),
      blurRadius: 0.0,
      spreadRadius: 1.0,
    ),
  ];
  static const shadowSheetLight = <BoxShadow>[
    BoxShadow(
      color: Color.fromRGBO(11, 13, 17, 0.14),
      offset: Offset(0.0, -12.0),
      blurRadius: 40.0,
      spreadRadius: 0.0,
    ),
  ];
  static const shadowSheetDark = <BoxShadow>[
    BoxShadow(
      color: Color.fromRGBO(0, 0, 0, 0.6),
      offset: Offset(0.0, -12.0),
      blurRadius: 40.0,
      spreadRadius: 0.0,
    ),
  ];
}

/// Type styles. Numerals use Archivo Narrow with tabular figures.
abstract final class KType {
  static const sans = 'Archivo';
  static const num = 'Archivo Narrow';
  static const tabular = <FontFeature>[FontFeature.tabularFigures()];
  static const numHero = TextStyle(
    fontFamily: 'Archivo Narrow',
    fontSize: 76.0,
    height: 0.9474,
    fontWeight: FontWeight.w700,
    fontVariations: [FontVariation('wght', 700)],
    letterSpacing: -0.76,
    fontFeatures: tabular,
  );
  static const numXl = TextStyle(
    fontFamily: 'Archivo Narrow',
    fontSize: 48.0,
    height: 1.0,
    fontWeight: FontWeight.w700,
    fontVariations: [FontVariation('wght', 700)],
    letterSpacing: -0.24,
    fontFeatures: tabular,
  );
  static const numLg = TextStyle(
    fontFamily: 'Archivo Narrow',
    fontSize: 34.0,
    height: 1.0588,
    fontWeight: FontWeight.w700,
    fontVariations: [FontVariation('wght', 700)],
    fontFeatures: tabular,
  );
  static const numMd = TextStyle(
    fontFamily: 'Archivo Narrow',
    fontSize: 24.0,
    height: 1.1667,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    fontFeatures: tabular,
  );
  static const numSm = TextStyle(
    fontFamily: 'Archivo Narrow',
    fontSize: 17.0,
    height: 1.2941,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    fontFeatures: tabular,
  );
  static const numXs = TextStyle(
    fontFamily: 'Archivo Narrow',
    fontSize: 13.0,
    height: 1.2308,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    fontFeatures: tabular,
  );
  static const titleLg = TextStyle(
    fontFamily: 'Archivo',
    fontSize: 30.0,
    height: 1.1333,
    fontWeight: FontWeight.w700,
    fontVariations: [FontVariation('wght', 700)],
    letterSpacing: -0.3,
  );
  static const title = TextStyle(
    fontFamily: 'Archivo',
    fontSize: 22.0,
    height: 1.2727,
    fontWeight: FontWeight.w700,
    fontVariations: [FontVariation('wght', 650)],
  );
  static const headline = TextStyle(
    fontFamily: 'Archivo',
    fontSize: 17.0,
    height: 1.2941,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
  );
  static const body = TextStyle(
    fontFamily: 'Archivo',
    fontSize: 16.0,
    height: 1.375,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
  );
  static const bodyStrong = TextStyle(
    fontFamily: 'Archivo',
    fontSize: 16.0,
    height: 1.375,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
  );
  static const callout = TextStyle(
    fontFamily: 'Archivo',
    fontSize: 15.0,
    height: 1.3333,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 500)],
  );
  static const label = TextStyle(
    fontFamily: 'Archivo',
    fontSize: 13.0,
    height: 1.3846,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 500)],
  );
  static const caption = TextStyle(
    fontFamily: 'Archivo',
    fontSize: 12.0,
    height: 1.3333,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 500)],
  );
}
