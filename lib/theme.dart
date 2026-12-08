import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const kBrand = Color(0xFF3E2329); // Dark Chocolate Espresso (Hinge-style)
const kBrandOrange = Color(0xFF6B3B45); // Warm Cocoa companion
const kBrandSoft = Color(0xFFF4ECEE); // Soft Warm Cocoa tint
const kInk = Color(0xFF1A1214);
const kMuted = Color(0xFF6E6265);
const kSoft = Color(0xFFF6F3F2);
const kBg = Color(0xFFFFFFFF);
const kLine = Color(0xFFEBE4E4);

/// Editorial serif display style for screen titles, profile names, and prompts.
TextStyle displayStyle({
  double size = 28,
  FontWeight weight = FontWeight.w700,
  Color color = kInk,
  double height = 1.15,
  double letterSpacing = -0.5,
}) {
  return GoogleFonts.fraunces(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kBrand,
    brightness: Brightness.light,
  ).copyWith(surface: kBg, primary: kBrand, onPrimary: Colors.white);

  final baseText = ThemeData.light().textTheme.apply(
        bodyColor: kInk,
        displayColor: kInk,
        fontFamily: GoogleFonts.plusJakartaSans().fontFamily,
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kBg,
    fontFamily: GoogleFonts.plusJakartaSans().fontFamily,
    textTheme: baseText,
    appBarTheme: AppBarTheme(
      backgroundColor: kBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      iconTheme: const IconThemeData(color: kInk),
      titleTextStyle: GoogleFonts.plusJakartaSans(
        color: kInk,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kBrand,
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
        textStyle: GoogleFonts.plusJakartaSans(
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kInk,
        side: const BorderSide(color: kLine),
        shape: const StadiumBorder(),
        textStyle: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: kBrand,
        textStyle: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    dividerTheme: const DividerThemeData(color: kLine, thickness: 1, space: 1),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: kInk,
      contentTextStyle: GoogleFonts.plusJakartaSans(
          color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
  );
}

InputDecoration inputDeco(String label, {String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(color: kMuted, fontWeight: FontWeight.w500),
      hintStyle: const TextStyle(color: kMuted),
      filled: true,
      fillColor: kSoft,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: kInk, width: 1.2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
