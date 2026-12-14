# Spendly Localization & Typography Guide

## Independent Bilingual Architecture
Spendly separates **Interface Language** from **Numeral Script**, supporting all four combinations simultaneously:
1. English UI + English Numerals (`৳ 1,25,450.00`)
2. English UI + Bengali Numerals (`৳ ১,২৫,৪৫০.০০`)
3. Bengali UI (`বাংলা`) + English Numerals (`৳ 1,25,450.00`)
4. Bengali UI (`বাংলা`) + Bengali Numerals (`৳ ১,২৫,৪৫০.০০`)

## Number Grouping Conventions
- **Bangladeshi Lakh / Crore (Default)**: `12,34,56,789.50` (`Thousand`, `Lakh`, `Crore`).
- **International (Optional)**: `123,456,789.50`.
- Input parsing (`MoneyFormatter.parseToMinorUnits`) accepts both English and Bengali digits as well as inline `+`/`-` expressions (e.g., `১২০০ + ৪৫০.৫০`).

## Offline-Bundled OFL Typography (`assets/fonts/`)
- **Plus Jakarta Sans** (`PlusJakartaSans-Variable.ttf`, SIL OFL 1.1) — Primary English UI & wordmark.
- **Hind Siliguri** (`Regular`, `Medium`, `SemiBold`, `Bold`, SIL OFL 1.1) — Primary Bengali UI & mixed BDT (`৳`) labels.
- **JetBrains Mono** (`JetBrainsMono-Variable.ttf`, SIL OFL 1.1) — Tabular monetary input displays.
- Official SIL OFL 1.1 license files are bundled in `assets/fonts/OFL-*.txt`.
