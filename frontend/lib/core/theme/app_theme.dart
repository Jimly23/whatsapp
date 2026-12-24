import 'package:flutter/material.dart';

class AppColors {
  // WhatsApp-inspired palette
  static const Color primaryTeal = Color(0xFF075E54);
  static const Color secondaryTeal = Color(0xFF128C7E);
  static const Color accentGreen = Color(0xFF25D366);
  static const Color lightChatBg = Color(0xFFEFEAE2);
  static const Color darkChatBg = Color(0xFF0B141A);

  static const Color outgoingBubbleLight = Color(0xFFD9FDD3);
  static const Color incomingBubbleLight = Color(0xFFFFFFFF);
  static const Color outgoingBubbleDark = Color(0xFF005C4B);
  static const Color incomingBubbleDark = Color(0xFF202C33);

  static const Color readTickBlue = Color(0xFF53BDEB);
  static const Color greyTick = Color(0xFF8696A0);
}

class AppTheme {
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryTeal,
        primary: AppColors.primaryTeal,
        secondary: AppColors.accentGreen,
        surface: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.primaryTeal,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.accentGreen,
        foregroundColor: Colors.white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.grey.shade100,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF111B21),
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.secondaryTeal,
        brightness: Brightness.dark,
        primary: AppColors.secondaryTeal,
        secondary: AppColors.accentGreen,
        surface: const Color(0xFF111B21),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF202C33),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.accentGreen,
        foregroundColor: Colors.black,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF202C33),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }
}
