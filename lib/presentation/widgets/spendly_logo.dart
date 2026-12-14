import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

enum SpendlyLogoVariant {
  lightPrimary,
  darkPrimary,
  monoWhite,
  monoDark,
  monoEmerald,
  iconLight,
  iconDark,
  transparentMark,
}

/// Renders the approved "Equilibrium Flow" Spendly logo using theme-adaptive
/// high-contrast vector assets and optical stroke thickening at <=24px.
class SpendlyLogo extends StatelessWidget {
  final double size;
  final SpendlyLogoVariant? variant;
  final bool showWordmark;

  const SpendlyLogo({
    super.key,
    this.size = 32,
    this.variant,
    this.showWordmark = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolved = variant ??
        (isDark
            ? SpendlyLogoVariant.darkPrimary
            : SpendlyLogoVariant.lightPrimary);

    final assetPath = switch (resolved) {
      SpendlyLogoVariant.lightPrimary =>
        'assets/logos/spendly_logo_light_primary.svg',
      SpendlyLogoVariant.darkPrimary =>
        'assets/logos/spendly_logo_dark_primary.svg',
      SpendlyLogoVariant.monoWhite =>
        'assets/logos/spendly_logo_mono_white.svg',
      SpendlyLogoVariant.monoDark =>
        'assets/logos/spendly_logo_mono_dark.svg',
      SpendlyLogoVariant.monoEmerald =>
        'assets/logos/spendly_logo_mono_emerald.svg',
      SpendlyLogoVariant.iconLight =>
        'assets/logos/spendly_icon_light_surface.svg',
      SpendlyLogoVariant.iconDark =>
        'assets/logos/spendly_icon_dark_surface.svg',
      SpendlyLogoVariant.transparentMark =>
        'assets/logos/spendly_mark_transparent.svg',
    };

    final mark = SvgPicture.asset(
      assetPath,
      width: size,
      height: size,
      semanticsLabel: 'Spendly Equilibrium Flow Logo',
    );

    if (!showWordmark) return mark;

    final wordColor =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final dotColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF059669);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 10),
        RichText(
          text: TextSpan(
            text: 'Spendly',
            style: TextStyle(
              fontFamily: 'PlusJakartaSans',
              fontSize: size * 0.62,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: wordColor,
            ),
            children: [
              TextSpan(
                text: '.',
                style: TextStyle(color: dotColor),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
