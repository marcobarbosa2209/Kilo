import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/kilo_tokens.dart';

export 'package:opennutritracker/core/design/kilo_tokens.dart';

/// Layout constants of the Kilo design (design-system.md, "Space, shape,
/// depth"). Named by role so screens never write a raw number.
abstract final class KLayout {
  /// Screen side margin.
  static const double margin = KSpace.s5;

  /// Between sections of a screen.
  static const double section = KSpace.s8;

  /// From the top bar of a pushed screen to its title.
  static const double topBarToTitle = KSpace.s2;

  /// Minimum row height.
  static const double rowMin = 56;

  /// Large ring on Today.
  static const double ringLg = 112;

  /// Food photo and row icon tile.
  static const double thumbSm = 36;

  /// Exercise still in lists.
  static const double thumb = 48;

  /// Photo tile beside a food's number.
  static const double photo = 88;

  /// Exercise media is distributed at this size and never scaled up.
  static const double exerciseMediaMax = 180;

  /// Height the design keeps free for the status bar.
  static const double statusBar = 54;

  /// Hairline.
  static const double hairline = KSize.hairline;
}

/// Motion durations (design-system.md, "Motion").
abstract final class KMotion {
  static const press = Duration(milliseconds: 120);
  static const tint = Duration(milliseconds: 150);
  static const sheet = Duration(milliseconds: 300);
  static const grow = Duration(milliseconds: 600);
  static const growCurve = Cubic(.2, .8, .2, 1);
}

extension KiloThemeContext on BuildContext {
  /// The Kilo semantic colours of the current theme.
  KiloColors get k =>
      Theme.of(this).extension<KiloColors>() ?? KiloColors.light;

  bool get isDark => Theme.of(this).brightness == Brightness.dark;

  List<BoxShadow> get shadowFloat =>
      isDark ? KShadows.shadowFloatDark : KShadows.shadowFloatLight;

  List<BoxShadow> get shadowSheet =>
      isDark ? KShadows.shadowSheetDark : KShadows.shadowSheetLight;

  /// True when the user asked the system to reduce motion.
  bool get reduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;
}

/// Material [ThemeData] built from the Kilo tokens, so any Material widget
/// left in the tree (pickers, dialogs, text selection) takes the Kilo look.
ThemeData buildKiloTheme(Brightness brightness) {
  final k = brightness == Brightness.dark ? KiloColors.dark : KiloColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: k.accent,
    onPrimary: k.onAccent,
    primaryContainer: k.accentSoft,
    onPrimaryContainer: k.accentInk,
    secondary: k.ink,
    onSecondary: k.bg,
    secondaryContainer: k.bgSunken,
    onSecondaryContainer: k.ink,
    tertiary: k.macroFat,
    onTertiary: k.onAccent,
    error: k.over,
    onError: k.onOver,
    errorContainer: k.overSoft,
    onErrorContainer: k.over,
    surface: k.bg,
    onSurface: k.ink,
    onSurfaceVariant: k.ink2,
    surfaceContainerLowest: k.bg,
    surfaceContainerLow: k.bgRaised,
    surfaceContainer: k.bgSunken,
    surfaceContainerHigh: k.bgSunken,
    surfaceContainerHighest: k.track,
    outline: k.lineControl,
    outlineVariant: k.line,
    surfaceTint: Colors.transparent,
    shadow: Colors.black,
    scrim: k.scrim,
    inverseSurface: k.ink,
    onInverseSurface: k.bg,
    inversePrimary: k.accentSoft,
  );
  TextStyle c(TextStyle s, [Color? color]) => s.copyWith(color: color ?? k.ink);
  final text = TextTheme(
    displayLarge: c(KType.numHero),
    displayMedium: c(KType.numXl),
    displaySmall: c(KType.numLg),
    headlineLarge: c(KType.titleLg),
    headlineMedium: c(KType.title),
    headlineSmall: c(KType.title),
    titleLarge: c(KType.title),
    titleMedium: c(KType.headline),
    titleSmall: c(KType.bodyStrong),
    bodyLarge: c(KType.body),
    bodyMedium: c(KType.callout),
    bodySmall: c(KType.label, k.ink2),
    labelLarge: c(KType.bodyStrong),
    labelMedium: c(KType.label, k.ink2),
    labelSmall: c(KType.caption, k.ink2),
  );
  final controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(KRadius.md),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: KType.sans,
    textTheme: text,
    scaffoldBackgroundColor: k.bg,
    canvasColor: k.bg,
    dividerColor: k.line,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    extensions: [k],
    cupertinoOverrideTheme: CupertinoThemeData(
      brightness: brightness,
      primaryColor: k.accent,
      scaffoldBackgroundColor: k.bg,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: k.accent,
      selectionColor: k.accentSoft,
      selectionHandleColor: k.accent,
    ),
    dividerTheme: DividerThemeData(
      color: k.line,
      thickness: KLayout.hairline,
      space: KLayout.hairline,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: k.bg,
      foregroundColor: k.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
      systemOverlayStyle: brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: k.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KRadius.lg),
        side: BorderSide(color: k.line, width: KLayout.hairline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: k.accent,
        foregroundColor: k.onAccent,
        minimumSize: const Size(64, KSize.controlH),
        shape: controlShape,
        textStyle: KType.bodyStrong,
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: k.accentInk,
        textStyle: KType.bodyStrong,
        minimumSize: const Size(KSize.tapMin, KSize.tapMin),
        shape: controlShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: k.ink,
        side: BorderSide(color: k.lineControl),
        minimumSize: const Size(64, KSize.controlH),
        shape: controlShape,
        textStyle: KType.bodyStrong,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: k.bgSunken,
      hintStyle: KType.body.copyWith(color: k.ink3),
      labelStyle: KType.label.copyWith(color: k.ink2),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: KSpace.s4,
        vertical: KSpace.s3,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KRadius.md),
        borderSide: BorderSide(color: k.lineControl),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KRadius.md),
        borderSide: BorderSide(color: k.lineControl),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KRadius.md),
        borderSide: BorderSide(color: k.focus, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(KRadius.md),
        borderSide: BorderSide(color: k.over, width: 2),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: k.bgRaised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KRadius.xl),
      ),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyLarge?.copyWith(color: k.ink2),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: k.bgRaised,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: k.scrim,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(KRadius.xl)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: k.ink,
      contentTextStyle: KType.callout.copyWith(color: k.bg),
      actionTextColor: k.bg,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(KRadius.md),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStatePropertyAll(k.bg),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? k.ink : k.lineControl,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: k.accent,
      linearTrackColor: k.track,
      circularTrackColor: k.track,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: k.bgRaised,
      surfaceTintColor: Colors.transparent,
      dayForegroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? k.bg : k.ink,
      ),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? k.ink : null,
      ),
      todayForegroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? k.bg : k.ink,
      ),
      todayBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? k.ink : null,
      ),
      todayBorder: BorderSide(color: k.ink),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}
