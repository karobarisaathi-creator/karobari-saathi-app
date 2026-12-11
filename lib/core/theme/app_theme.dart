// lib/core/theme/app_theme.dart
import 'package:flutter/material.dart';

abstract final class AppTheme {
  // برانڈ اور بنیادی رنگ
  static const Color primaryColor = Color(0xFF728F4A); // زیتونی سبز (Olive Green)
  static const Color themeColor = Color(0xFF0B81F1); // ZALOOQ Account Theme Color
  static const Color darkColor = Color(0xFF123248);
  static const Color lightColor = Color(0xFFFFFFFF);
  static const Color slateColor = Color(0xFF607D8B); // سرمئی رنگ (Grey/BlueGrey)
  static const Color textSecondary = Color(0xFF757575);

  // مالی اور اسٹیٹس رنگ
  static const Color incomeColor = Color(0xFF165D11); // جمع / وصول شدہ
  static const Color expenseColor = Color(0xFFC83120); // بنام / خرچ
  static const Color verifiedGold = Color(0xFFB77B18);
  static const Color purpleColor = Color(0xFF8B5CF6);


  // پس منظر اور سطح
  static const Color scaffoldBackground = Color(0xFFFFFFFF);
  static const Color backgroundColor = Color(0xFFE8EAF0);

  // بڑا ہیڈر کارڈ
  static const Color headerCardBg = Color(0xFF728F4A);
  static const Color headerCardText = Color(0xFFFFFFFF);
  static const Color headerCardSubtext = Color(0xFFEDF2E6);

  // ان پٹ اور فوکس
  static const Color inputBorder = Color(0xFF9E9E9E);
  static const Color inputFill = Color(0xFFFFFFFF);
  static const Color inputFocusBorder = themeColor;
  static const Color inputFocusFill = Color(0xFFF3F8FF);

  static OutlineInputBorder _border(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  static ThemeData get lightTheme {
    final fillColor = WidgetStateColor.resolveWith((states) {
      if (states.contains(WidgetState.focused)) {
        return inputFocusFill;
      }
      return inputFill;
    });

    return ThemeData(
      useMaterial3: true,
      primaryColor: themeColor,
      scaffoldBackgroundColor: lightColor,
      splashColor: themeColor.withValues(alpha: 0.1),
      highlightColor: Colors.transparent,
      hoverColor: themeColor.withValues(alpha: 0.05),
      colorScheme: ColorScheme.fromSeed(
        seedColor: themeColor,
        primary: themeColor,
        secondary: darkColor,
        surface: lightColor,
        onSurface: darkColor,
        surfaceTint: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: lightColor,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: darkColor,
        foregroundColor: lightColor,
        elevation: 0,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fillColor,
        border: _border(inputBorder),
        enabledBorder: _border(inputBorder),
        focusedBorder: _border(inputFocusBorder, width: 1.5),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: themeColor,
          foregroundColor: lightColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}