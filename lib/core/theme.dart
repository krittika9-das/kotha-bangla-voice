import 'dart:ui';
import 'package:flutter/material.dart';

@immutable
class KothaColors extends ThemeExtension<KothaColors> {
  const KothaColors({
    required this.brandTeal,
    required this.tealSoft,
    required this.indigoSoft,
    required this.warningBg,
    required this.warningText,
    required this.successBg,
    required this.successText,
  });

  final Color brandTeal;
  final Color tealSoft;
  final Color indigoSoft;
  final Color warningBg;
  final Color warningText;
  final Color successBg;
  final Color successText;

  static const KothaColors light = KothaColors(
    brandTeal: Color(0xFF0D9488),
    tealSoft: Color(0xFFCCFBF1),
    indigoSoft: Color(0xFFE0E7FF),
    warningBg: Color(0xFFFEF3C7),
    warningText: Color(0xFF92400E),
    successBg: Color(0xFFDCFCE7),
    successText: Color(0xFF166534),
  );

  @override
  KothaColors copyWith({
    Color? brandTeal,
    Color? tealSoft,
    Color? indigoSoft,
    Color? warningBg,
    Color? warningText,
    Color? successBg,
    Color? successText,
  }) {
    return KothaColors(
      brandTeal: brandTeal ?? this.brandTeal,
      tealSoft: tealSoft ?? this.tealSoft,
      indigoSoft: indigoSoft ?? this.indigoSoft,
      warningBg: warningBg ?? this.warningBg,
      warningText: warningText ?? this.warningText,
      successBg: successBg ?? this.successBg,
      successText: successText ?? this.successText,
    );
  }

  @override
  KothaColors lerp(ThemeExtension<KothaColors>? other, double t) {
    if (other is! KothaColors) return this;
    return KothaColors(
      brandTeal: Color.lerp(brandTeal, other.brandTeal, t)!,
      tealSoft: Color.lerp(tealSoft, other.tealSoft, t)!,
      indigoSoft: Color.lerp(indigoSoft, other.indigoSoft, t)!,
      warningBg: Color.lerp(warningBg, other.warningBg, t)!,
      warningText: Color.lerp(warningText, other.warningText, t)!,
      successBg: Color.lerp(successBg, other.successBg, t)!,
      successText: Color.lerp(successText, other.successText, t)!,
    );
  }
}

class KothaTheme {
  KothaTheme._();

  static const String fontEnglish = 'PlusJakartaSans';
  static const String fontBengali = 'HindSiliguri';

  static TextStyle tabular(TextStyle base) {
    return base.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  static TextStyle bengali({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double height = 1.45,
  }) {
    return TextStyle(
      fontFamily: fontBengali,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? const Color(0xFF0F172A),
      height: height,
    );
  }

  static ThemeData light() {
    const colorScheme = ColorScheme.light(
      primary: Color(0xFF1E1B4B),
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFE3DFFF),
      onPrimaryContainer: Color(0xFF1E1B4B),
      secondary: Color(0xFF006A61),
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFCCFBF1),
      onSecondaryContainer: Color(0xFF005049),
      error: Color(0xFFBA1A1A),
      onError: Colors.white,
      surface: Color(0xFFF8FAFC),
      onSurface: Color(0xFF0F172A),
      onSurfaceVariant: Color(0xFF475569),
      outline: Color(0xFF64748B),
      outlineVariant: Color(0xFFCBD5E1),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Color(0xFFF1F5F9),
      surfaceContainer: Color(0xFFE2E8F0),
      surfaceContainerHigh: Color(0xFFCBD5E1),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      fontFamily: fontEnglish,
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      extensions: const <ThemeExtension<dynamic>>[KothaColors.light],
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF8FAFC),
        foregroundColor: Color(0xFF0F172A),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardTheme(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFFE2E8F0), width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF1F5F9),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF006A61), width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return KothaColors.light.brandTeal;
          }
          return const Color(0xFFCBD5E1);
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.secondary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontEnglish,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: KothaColors.light.tealSoft,
        elevation: 0,
        height: 70,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontEnglish,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? const Color(0xFF1E1B4B)
                : const Color(0xFF475569),
          );
        }),
      ),
    );
  }
}

extension KothaThemeX on BuildContext {
  KothaColors get kothaColors =>
      Theme.of(this).extension<KothaColors>() ?? KothaColors.light;
}
