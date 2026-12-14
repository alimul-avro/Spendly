# Spendly Liquid Glass Design System (Implementation Reference)

Implemented faithfully from the locked Phase 1 design system (`spendly_glass_design_system.md` & `spendly_phase1_final_audit_report.md`).

## Brand Identity — The Equilibrium Flow
- **Vector Assets**: `assets/logos/` contains all theme-adaptive SVG variations (Light Primary, Dark Primary, White Mono, Dark Mono, Emerald Mono, Light Icon, Dark Icon, Transparent Master).
- **Platform Icons**:
  - Windows 11: Multi-resolution `windows/runner/resources/app_icon.ico` (`16, 24, 32, 48, 64, 128, 256px` with optical stroke thickening at `<= 24px`).
  - Android 15+: Adaptive vector icon (`mipmap-anydpi-v26/ic_launcher.xml` + foreground, gradient background, and Material You monochrome drawable).

## 4-Tier Optical Depth & WCAG 2.1 Contrast
- **Tier 0 (`SpendlyAmbientCanvas`)**: Static radial gradient ambient canvas (`#EEF4F8` Light / `#071318` Dark) — zero idle CPU/GPU.
- **Tier 1 (`GlassSurface(tier: GlassTier.shell)`)**: Translucent navigation sidebar, top bar, and Android floating bottom pill dock (`BackdropFilter` blur `18px`).
- **Tier 2 (`GlassSurface(tier: GlassTier.card)`)**: Specular semi-translucent KPI & content cards (no nested blur).
- **Tier 3 (`DataWell`)**: `90%–93%` opaque financial data wells with **zero** `BackdropFilter` behind text, tables, and charts (`17.71:1` Light / `17.72:1` Dark AAA contrast).
- **Tier 4 (`GlassSurface(tier: GlassTier.modal)`)**: Floating dialogs & Android bottom sheets (`24px` blur).
- **WCAG Corrections Enforced**:
  - Primary CTA buttons: `#FFFFFF` on `#047857` (`5.48:1` AA).
  - Dark muted text: `#94A3B8` on `#08151A` (`7.23:1` AAA).
  - Light primary logo center dot: `#D97706` (`3.19:1` AA non-text on `#FFFFFF`).

## Performance Fallbacks
- Maximum simultaneous `BackdropFilter` layers capped at `<= 2` (Shell + Active Modal).
- **Low-GPU Solid Surface Mode** in Settings immediately disables all `BackdropFilter` layers and ambient orbs, rendering crisp solid `#FFFFFF` / `#0E222B` surfaces while retaining specular borders.
- **Reduced Motion** in Settings removes sidebar/shell animation durations (`Duration.zero`).
