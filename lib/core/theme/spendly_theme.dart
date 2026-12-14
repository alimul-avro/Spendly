import 'package:flutter/material.dart';

/// Exact WCAG-audited Apple Liquid Glass design tokens for Spendly.
/// Matches `spendly_glass_design_system.md` and `spendly_phase1_final_audit_report.md`.
@immutable
class SpendlyGlassTokens extends ThemeExtension<SpendlyGlassTokens> {
  final bool isDark;
  final Color canvasBg;
  final Color ambientOrbEmerald;
  final Color ambientOrbTeal;
  final Color ambientOrbGold;

  // Tier 1: Shell Glass (Sidebar, Top Bar, Bottom Dock)
  final Color shellGlassBg;
  final Color shellSolidFallbackBg;

  // Tier 2: Card Glass (Dashboard KPIs, Account Vaults, Budget Cards)
  final Color cardGlassStart;
  final Color cardGlassEnd;
  final Color cardSolidFallbackBg;

  // Tier 3: High-Readability Opaque Financial Data Wells (90%-93% opacity, zero blur behind text)
  final Color dataWellBg;
  final Color dataWellBorder;

  // Tier 4: Floating Modals & Bottom Sheets
  final Color modalGlassBg;

  // Specular Rim & Dividers
  final Color specularBorder;
  final Color specularHighlightTop;
  final Color divider;
  final Color shadowColor;

  // Typography & Financial Semantics (WCAG 2.1 AA / AAA verified)
  final Color textPrimary; // 17.71:1 Light / 17.72:1 Dark AAA
  final Color textSecondary; // 10.27:1 Light / 12.49:1 Dark AAA
  final Color textMuted; // 4.63:1 Light AA / 7.23:1 Dark AAA
  final Color ctaPrimaryBg; // #047857 (5.48:1 AA with #FFFFFF)
  final Color incomeColor; // #047857 Light (5.44:1) / #34D399 Dark (9.65:1)
  final Color expenseColor; // #BE123C Light (6.24:1) / #FB7185 Dark (6.89:1)
  final Color warningColor; // #B45309 Light (4.98:1) / #FBBF24 Dark (11.11:1)
  final Color tealAccent; // #0F766E Light / #2DD4BF Dark

  const SpendlyGlassTokens({
    required this.isDark,
    required this.canvasBg,
    required this.ambientOrbEmerald,
    required this.ambientOrbTeal,
    required this.ambientOrbGold,
    required this.shellGlassBg,
    required this.shellSolidFallbackBg,
    required this.cardGlassStart,
    required this.cardGlassEnd,
    required this.cardSolidFallbackBg,
    required this.dataWellBg,
    required this.dataWellBorder,
    required this.modalGlassBg,
    required this.specularBorder,
    required this.specularHighlightTop,
    required this.divider,
    required this.shadowColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.ctaPrimaryBg,
    required this.incomeColor,
    required this.expenseColor,
    required this.warningColor,
    required this.tealAccent,
  });

  static const light = SpendlyGlassTokens(
    isDark: false,
    canvasBg: Color(0xFFEEF4F8),
    ambientOrbEmerald: Color(0x2410B981),
    ambientOrbTeal: Color(0x1A0F766E),
    ambientOrbGold: Color(0x16F59E0B),
    shellGlassBg: Color(0xB8FFFFFF), // 72%
    shellSolidFallbackBg: Color(0xFFFFFFFF),
    cardGlassStart: Color(0xD6FFFFFF), // 84%
    cardGlassEnd: Color(0xA8FFFFFF), // 66%
    cardSolidFallbackBg: Color(0xFFFFFFFF),
    dataWellBg: Color(0xEDFFFFFF), // 93%
    dataWellBorder: Color(0xFFE2E8F0),
    modalGlassBg: Color(0xE6FFFFFF), // 90%
    specularBorder: Color(0xBF94A3B8),
    specularHighlightTop: Color(0xF2FFFFFF),
    divider: Color(0x140F172A),
    shadowColor: Color(0x120F172A),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    textMuted: Color(0xFF64748B),
    ctaPrimaryBg: Color(0xFF047857),
    incomeColor: Color(0xFF047857),
    expenseColor: Color(0xFFBE123C),
    warningColor: Color(0xFFB45309),
    tealAccent: Color(0xFF0F766E),
  );

  static const dark = SpendlyGlassTokens(
    isDark: true,
    canvasBg: Color(0xFF071318),
    ambientOrbEmerald: Color(0x3810B981),
    ambientOrbTeal: Color(0x420F766E),
    ambientOrbGold: Color(0x22F59E0B),
    shellGlassBg: Color(0xB30A1A21), // 70%
    shellSolidFallbackBg: Color(0xFF0A1920),
    cardGlassStart: Color(0xBD0D232C), // 74%
    cardGlassEnd: Color(0x9409181F), // 58%
    cardSolidFallbackBg: Color(0xFF0E222B),
    dataWellBg: Color(0xE6071318), // 90%
    dataWellBorder: Color(0x2E2DD4BF),
    modalGlassBg: Color(0xDB0C1F27), // 86%
    specularBorder: Color(0x3D2DD4BF),
    specularHighlightTop: Color(0x24FFFFFF),
    divider: Color(0x17F8FAFC),
    shadowColor: Color(0x7A000000),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFCBD5E1),
    textMuted: Color(0xFF94A3B8),
    ctaPrimaryBg: Color(0xFF047857),
    incomeColor: Color(0xFF34D399),
    expenseColor: Color(0xFFFB7185),
    warningColor: Color(0xFFFBBF24),
    tealAccent: Color(0xFF2DD4BF),
  );

  @override
  SpendlyGlassTokens copyWith({bool? isDark}) => this;

  @override
  SpendlyGlassTokens lerp(ThemeExtension<SpendlyGlassTokens>? other, double t) {
    if (other is! SpendlyGlassTokens) return this;
    return t < 0.5 ? this : other;
  }
}

class SpendlyTheme {
  static ThemeData build({
    required bool isDark,
    required String languageCode,
  }) {
    final tokens = isDark ? SpendlyGlassTokens.dark : SpendlyGlassTokens.light;
    final primaryFont = languageCode == 'bn' ? 'HindSiliguri' : 'PlusJakartaSans';
    final fallbackFonts = languageCode == 'bn'
        ? const ['PlusJakartaSans', 'sans-serif']
        : const ['HindSiliguri', 'sans-serif'];

    final colorScheme = ColorScheme(
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: tokens.ctaPrimaryBg,
      onPrimary: Colors.white,
      secondary: tokens.tealAccent,
      onSecondary: isDark ? const Color(0xFF042F2E) : Colors.white,
      error: tokens.expenseColor,
      onError: Colors.white,
      surface: tokens.cardSolidFallbackBg,
      onSurface: tokens.textPrimary,
    );

    final baseText = (isDark ? ThemeData.dark() : ThemeData.light()).textTheme;

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvasBg,
      fontFamily: primaryFont,
      fontFamilyFallback: fallbackFonts,
      dividerColor: tokens.divider,
      textTheme: baseText.apply(
        bodyColor: tokens.textPrimary,
        displayColor: tokens.textPrimary,
        fontFamily: primaryFont,
        fontFamilyFallback: fallbackFonts,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: tokens.ctaPrimaryBg,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: TextStyle(
            fontFamily: primaryFont,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: tokens.ctaPrimaryBg,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: TextStyle(
            fontFamily: primaryFont,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.dataWellBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.dataWellBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.dataWellBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.ctaPrimaryBg, width: 1.6),
        ),
        labelStyle: TextStyle(color: tokens.textSecondary, fontSize: 13),
        hintStyle: TextStyle(color: tokens.textMuted, fontSize: 13),
      ),
      extensions: [tokens],
    );
  }
}

extension SpendlyThemeContext on BuildContext {
  SpendlyGlassTokens get glass =>
      Theme.of(this).extension<SpendlyGlassTokens>() ?? SpendlyGlassTokens.dark;
}
