import 'package:flutter/material.dart';

abstract final class WorkerTheme {
  static const navy = Color(0xFF0B2239);
  static const blue = Color(0xFF1D4ED8);
  static const paleBlue = Color(0xFFDBEAFE);
  static const canvas = Color(0xFFF8FAFC);
  static const ink = Color(0xFF172033);
  static const muted = Color(0xFF475569);
  static const line = Color(0xFFCBD5E1);

  static const danger = Color(0xFF991B1B);
  static const dangerSurface = Color(0xFFFEF2F2);
  static const caution = Color(0xFF92400E);
  static const cautionSurface = Color(0xFFFFFBEB);
  static const success = Color(0xFF166534);
  static const successSurface = Color(0xFFF0FDF4);

  static ThemeData get light {
    final colors = ColorScheme.fromSeed(seedColor: blue).copyWith(
      primary: blue,
      onPrimary: Colors.white,
      primaryContainer: paleBlue,
      onPrimaryContainer: const Color(0xFF1E40AF),
      surface: Colors.white,
      onSurface: ink,
      onSurfaceVariant: muted,
      outline: const Color(0xFF64748B),
      outlineVariant: line,
      error: const Color(0xFF9A3412),
      errorContainer: const Color(0xFFFFF7ED),
      onErrorContainer: const Color(0xFF9A3412),
    );
    final base = ThemeData(useMaterial3: true, colorScheme: colors);

    return base.copyWith(
      scaffoldBackgroundColor: canvas,
      textTheme: base.textTheme.copyWith(
        headlineLarge: base.textTheme.headlineLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -1.2,
        ),
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.8,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
      ),
      dividerColor: line,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: Color(0xFF64748B)),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: base.textTheme.labelLarge?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: colors.primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(
          base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
