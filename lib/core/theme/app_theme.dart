import 'package:flutter/material.dart';
import 'package:mini_trade_lab/core/theme/stock_color_extension.dart';

/// Cấu hình Light / Dark Theme tích hợp [StockColorExtension].
abstract final class AppTheme {
  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      primary: Color(0xFF2F80ED),
      secondary: Color(0xFF00E676),
      surface: Color(0xFF0E121A),
      error: Color(0xFFFF5252),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFF0E121A),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF161B26),
        elevation: 0,
        centerTitle: false,
      ),
      extensions: const [StockColorExtension.dark],
    );
  }

  static ThemeData light() {
    const colorScheme = ColorScheme.light(
      primary: Color(0xFF1565C0),
      secondary: Color(0xFF00A854),
      surface: Color(0xFFF5F7FA),
      error: Color(0xFFD93025),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFFF5F7FA),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFFFFFFF),
        foregroundColor: Color(0xFF111827),
        elevation: 0,
        centerTitle: false,
      ),
      extensions: const [StockColorExtension.light],
    );
  }
}
