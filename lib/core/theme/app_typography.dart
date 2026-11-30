import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Typography pairing:
/// - Urbanist: geometric display headers, titles, and navigation.
/// - JetBrains Mono: URLs, SHA-256/pHash fingerprints, EXIF tags, latency timers, confidence %.
abstract final class AppTypography {
  static TextTheme buildTextTheme({
    required Color primaryText,
    required Color secondaryText,
  }) {
    return TextTheme(
      displaySmall: GoogleFonts.urbanist(
        fontSize: 30,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        color: primaryText,
      ),
      headlineMedium: GoogleFonts.urbanist(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: primaryText,
      ),
      headlineSmall: GoogleFonts.urbanist(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: primaryText,
      ),
      titleLarge: GoogleFonts.urbanist(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: primaryText,
      ),
      titleMedium: GoogleFonts.urbanist(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: primaryText,
      ),
      titleSmall: GoogleFonts.urbanist(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        color: secondaryText,
      ),
      bodyLarge: GoogleFonts.urbanist(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        height: 1.45,
        color: primaryText,
      ),
      bodyMedium: GoogleFonts.urbanist(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: primaryText,
      ),
      bodySmall: GoogleFonts.urbanist(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: secondaryText,
      ),
      labelLarge: GoogleFonts.urbanist(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.15,
        color: primaryText,
      ),
      labelMedium: GoogleFonts.urbanist(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: secondaryText,
      ),
      labelSmall: GoogleFonts.urbanist(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
        color: secondaryText,
      ),
    );
  }

  static TextStyle mono({
    double fontSize = 12,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
    double? height,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }
}
