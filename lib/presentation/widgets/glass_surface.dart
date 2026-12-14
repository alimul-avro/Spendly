import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme/spendly_theme.dart';

enum GlassTier {
  shell, // Tier 1: Sidebar, Top Bar, Floating Bottom Pill Dock
  card, // Tier 2: Dashboard Cards, Account Vaults, Budget Cards
  modal, // Tier 4: Floating Dialogs & Android Bottom Sheets
}

/// Tier-0 Static Ambient Canvas positioned cleanly behind translucent glass shells.
/// Automatically collapses to a clean solid canvas when [lowGpuSolidMode] is active.
class SpendlyAmbientCanvas extends StatelessWidget {
  final Widget child;
  final bool lowGpuSolidMode;

  const SpendlyAmbientCanvas({
    super.key,
    required this.child,
    this.lowGpuSolidMode = false,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Container(
      color: g.canvasBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!lowGpuSolidMode) ...[
            // Top-left Emerald ambient refraction orb (static, 0% idle CPU)
            Positioned(
              top: -110,
              left: -90,
              child: IgnorePointer(
                child: Container(
                  width: 340,
                  height: 340,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [g.ambientOrbEmerald, Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
            // Center-right Deep Teal refraction orb
            Positioned(
              top: 160,
              right: -120,
              child: IgnorePointer(
                child: Container(
                  width: 380,
                  height: 380,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [g.ambientOrbTeal, Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
            // Bottom-left subtle Taka Gold aura
            Positioned(
              bottom: -120,
              left: 140,
              child: IgnorePointer(
                child: Container(
                  width: 300,
                  height: 300,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [g.ambientOrbGold, Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
          ],
          child,
        ],
      ),
    );
  }
}

/// Layered Apple Liquid Glass container supporting Tier 1 (Shell), Tier 2 (Card),
/// and Tier 4 (Modal) surfaces.
///
/// Performance & Fallback Guarantee:
/// - Applies `BackdropFilter` ONLY on Shell and Modal tiers (capped at <=2 blur
///   layers globally) so mid-range Android and Windows devices stay smooth.
/// - Disables `BackdropFilter` automatically when [lowGpuSolidMode] is true.
class GlassSurface extends StatelessWidget {
  final Widget child;
  final GlassTier tier;
  final bool lowGpuSolidMode;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? accentBorderColor;

  const GlassSurface({
    super.key,
    required this.child,
    this.tier = GlassTier.card,
    this.lowGpuSolidMode = false,
    this.padding = const EdgeInsets.all(14),
    this.borderRadius = 16,
    this.accentBorderColor,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final radius = BorderRadius.circular(borderRadius);
    final useBlur = !lowGpuSolidMode &&
        (tier == GlassTier.shell || tier == GlassTier.modal);
    final sigma = tier == GlassTier.modal ? 24.0 : 18.0;

    final BoxDecoration decoration;
    if (lowGpuSolidMode) {
      decoration = BoxDecoration(
        color: tier == GlassTier.shell
            ? g.shellSolidFallbackBg
            : g.cardSolidFallbackBg,
        borderRadius: radius,
        border: Border.all(
          color: accentBorderColor ?? g.specularBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: g.shadowColor,
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      );
    } else if (tier == GlassTier.card) {
      decoration = BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [g.cardGlassStart, g.cardGlassEnd],
        ),
        borderRadius: radius,
        border: Border.all(
          color: accentBorderColor ?? g.specularBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: g.shadowColor,
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      );
    } else {
      decoration = BoxDecoration(
        color: tier == GlassTier.modal ? g.modalGlassBg : g.shellGlassBg,
        borderRadius: radius,
        border: Border.all(
          color: accentBorderColor ?? g.specularBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: g.shadowColor,
            blurRadius: tier == GlassTier.modal ? 32 : 20,
            offset: const Offset(0, 10),
          ),
        ],
      );
    }

    final inner = Container(
      padding: padding,
      decoration: decoration,
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );

    if (!useBlur) {
      return ClipRRect(borderRadius: radius, child: inner);
    }

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: inner,
      ),
    );
  }
}

/// Tier-3 High-Readability Financial Data Well (90%-93% opaque, zero blur).
/// Used for transaction rows, numeric displays, chart plot canvases, and inputs
/// so financial figures always retain WCAG AAA contrast (~17.7:1).
class DataWell extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? borderColor;

  const DataWell({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    this.borderRadius = 12,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: g.dataWellBg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor ?? g.dataWellBorder, width: 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}
