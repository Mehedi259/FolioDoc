import 'package:flutter/material.dart';

/// Editorial Slate & Paper theme tokens for FolioDoc.
final class AppTheme {
  AppTheme._();

  static const Color navyPrimary = Color(0xFF0F1A2E);
  static const Color cobaltAccent = Color(0xFF2563EB);
  static const Color pdfCrimson = Color(0xFFDC2626);
  static const Color pdfSurfaceLight = Color(0xFFFEE2E2);
  static const Color pdfSurfaceDark = Color(0xFF3F1D24);
  static const Color wordBlue = Color(0xFF2563EB);
  static const Color wordSurfaceLight = Color(0xFFDBEAFE);
  static const Color wordSurfaceDark = Color(0xFF172554);

  // Share target brand colors
  static const Color whatsAppGreen = Color(0xFF25D366);
  static const Color messengerBlue = Color(0xFF0084FF);
  static const Color telegramSky = Color(0xFF229ED9);

  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: navyPrimary,
      onPrimary: Colors.white,
      secondary: cobaltAccent,
      onSecondary: Colors.white,
      error: pdfCrimson,
      onError: Colors.white,
      surface: Color(0xFFF8FAFC),
      onSurface: Color(0xFF0F172A),
      surfaceContainerHighest: Color(0xFFE2E8F0),
      onSurfaceVariant: Color(0xFF475569),
      outlineVariant: Color(0xFFE2E8F0),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFFF6F7FB),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF6F7FB),
        foregroundColor: Color(0xFF0F172A),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE8ECF4)),
        ),
        margin: EdgeInsets.zero,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: navyPrimary,
        foregroundColor: Colors.white,
        elevation: 3,
      ),
    );
  }

  static ThemeData dark() {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFF60A5FA),
      onPrimary: Color(0xFF0A1220),
      secondary: Color(0xFF38BDF8),
      onSecondary: Color(0xFF082F49),
      error: Color(0xFFF87171),
      onError: Color(0xFF450A0A),
      surface: Color(0xFF0B1120),
      onSurface: Color(0xFFF1F5F9),
      surfaceContainerHighest: Color(0xFF1E293B),
      onSurfaceVariant: Color(0xFF94A3B8),
      outlineVariant: Color(0xFF1E293B),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFF0B1120),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0B1120),
        foregroundColor: Color(0xFFF1F5F9),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF111A2E),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF1E293B)),
        ),
        margin: EdgeInsets.zero,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: Color(0xFF2563EB),
        foregroundColor: Colors.white,
        elevation: 3,
      ),
    );
  }
}

