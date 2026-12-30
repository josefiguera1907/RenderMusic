import 'package:flutter/material.dart';

class AppTheme {
  static const Color _spotifyBlack = Color(0xFF121212);
  static const Color _spotifyDark = Color(0xFF181818);
  static const Color _spotifyCard = Color(0xFF282828);
  static const Color _spotifyHover = Color(0xFF333333);
  static const Color _spotifyGreen = Color(0xFF1DB954);
  static const Color _spotifyGreenDark = Color(0xFF1AA34A);
  static const Color _spotifyLight = Color(0xFFB3B3B3);
  static const Color _spotifyWhite = Color(0xFFFFFFFF);
  static const Color _spotifySubtext = Color(0xFFA7A7A7);

  static Color get black => _spotifyBlack;
  static Color get dark => _spotifyDark;
  static Color get card => _spotifyCard;
  static Color get hover => _spotifyHover;
  static Color get green => _spotifyGreen;
  static Color get greenDark => _spotifyGreenDark;
  static Color get light => _spotifyLight;
  static Color get white => _spotifyWhite;
  static Color get subtext => _spotifySubtext;

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _spotifyBlack,
      primaryColor: _spotifyGreen,
      colorScheme: const ColorScheme.dark(
        primary: _spotifyGreen,
        secondary: _spotifyGreen,
        surface: _spotifyDark,
        onPrimary: _spotifyWhite,
        onSecondary: _spotifyWhite,
        onSurface: _spotifyWhite,
      ),
      cardColor: _spotifyCard,
      hoverColor: _spotifyHover,
      dividerColor: const Color(0xFF282828),
      appBarTheme: const AppBarTheme(
        backgroundColor: _spotifyDark,
        foregroundColor: _spotifyWhite,
        elevation: 0,
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: _spotifyBlack,
        selectedIconTheme: IconThemeData(color: _spotifyWhite),
        unselectedIconTheme: IconThemeData(color: _spotifySubtext),
        selectedLabelTextStyle: TextStyle(
          color: _spotifyWhite,
          fontWeight: FontWeight.bold,
        ),
        unselectedLabelTextStyle: TextStyle(color: _spotifySubtext),
      ),
      iconTheme: const IconThemeData(color: _spotifySubtext),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          color: _spotifyWhite,
          fontWeight: FontWeight.bold,
        ),
        headlineMedium: TextStyle(
          color: _spotifyWhite,
          fontWeight: FontWeight.bold,
        ),
        headlineSmall: TextStyle(
          color: _spotifyWhite,
          fontWeight: FontWeight.w600,
        ),
        titleLarge: TextStyle(
          color: _spotifyWhite,
          fontWeight: FontWeight.w600,
        ),
        titleMedium: TextStyle(color: _spotifyWhite),
        titleSmall: TextStyle(color: _spotifyWhite),
        bodyLarge: TextStyle(color: _spotifyWhite),
        bodyMedium: TextStyle(color: _spotifyLight),
        bodySmall: TextStyle(color: _spotifySubtext),
        labelLarge: TextStyle(
          color: _spotifyWhite,
          fontWeight: FontWeight.w500,
        ),
        labelMedium: TextStyle(color: _spotifySubtext),
        labelSmall: TextStyle(color: _spotifySubtext),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: _spotifyGreen,
        inactiveTrackColor: _spotifyHover,
        thumbColor: _spotifyWhite,
        overlayColor: _spotifyGreen.withAlpha(50),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: _spotifyGreen,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _spotifyHover,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _spotifyWhite, width: 1),
        ),
        hintStyle: const TextStyle(color: _spotifySubtext),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: _spotifyGreen,
          foregroundColor: _spotifyWhite,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(500),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: _spotifyWhite),
      ),
    );
  }
}
