# Spendly — Offline PDF Financial Report Export

Spendly includes a dedicated offline multi-page PDF report generator (`lib/domain/services/pdf_report_service.dart`) that compiles branded A4 financial statements locally on Windows 11 and Android 15+ with zero external services or internet connectivity.

---

## 1. Supported Report Modes

Available from **Data Management → PDF Reports** and directly from **Transactions → Export Current View as PDF**:

| Mode | Period Calculation | Dynamic Filename Convention |
|---|---|---|
| **Daily Report** | Single calendar day (`00:00:00` – `23:59:59`) | `Spendly_Daily_Report_YYYY-MM-DD.pdf` |
| **Weekly Report** | 7-day range aligned to user's configured **First Day of Week** (Saturday, Sunday, or Monday in Settings) | `Spendly_Weekly_Report_YYYY-MM-DD_to_YYYY-MM-DD.pdf` |
| **Monthly Report** | Full calendar month (`1st` – last day) | `Spendly_Monthly_Report_YYYY-MM.pdf` |
| **Yearly Report** | Full calendar year (`Jan 1` – `Dec 31`) | `Spendly_Yearly_Report_YYYY.pdf` |
| **Custom Date Range** | Inclusive user-selected start & end dates (rejects `end < start`) | `Spendly_Custom_Report_YYYY-MM-DD_to_YYYY-MM-DD.pdf` |
| **Export Current View as PDF** | Exact active Transactions filters & sort order across ALL matching rows | `Spendly_Transactions_<SortSlug>.pdf` (e.g., `Spendly_Transactions_Amount_High_to_Low.pdf`) |

---

## 2. Financial Accuracy & Parity

`PdfReportService` delegates all calculations to Spendly's integer-only `FinancialEngine`:
- **Exact Minor Units**: All calculations use 64-bit integer minor units (`100 = 1.00`), zero floating-point drift.
- **Transfers Excluded from Income/Expense**: Internal account transfers (`transferOut` / `transferIn`) do not inflate income or expense totals; any transfer fee (`feeMinor`) is accounted for as an expense.
- **Refunds Offset Expenses**: Refund transactions reduce net expense and their category totals (clamped at zero).
- **Historical Multi-Currency Conversion**: Foreign-currency transactions convert to the user's reporting currency (default `BDT ৳`) using historical `exchange_rates`; any currencies missing an FX rate are explicitly flagged in a warning note inside the PDF summary box.
- **Opening & Closing Balance Context**: Period reports compute total active wealth immediately before period start and at period end.

---

## 3. Layout, Multi-Page Pagination & Branding

- **Branded Header (repeated on every page)**: Spendly's **Equilibrium Flow** vector SVG logo (`assets/logos/spendly_logo_light_primary.svg`), localized report title, period label, reporting currency, and generation timestamp.
- **Active Sort & Filter Banner**: Displays the exact sort criterion and active filter badges when exporting filtered/sorted views.
- **Executive Summary Card**: Income (`+`), Net Expenses (`-`), Net Savings, Transaction Count, plus Opening Balance, Closing Balance, and Refund total when applicable.
- **Spending by Category Breakdown**: Top expense categories ranked highest-to-lowest with right-aligned amounts.
- **Multi-Page Transaction Ledger**: Built with `pw.TableHelper.fromTextArray`:
  - Exports **ALL matching transactions** (never truncated to a single screen/page).
  - Preserves **exact row order** from `TransactionQueryEngine` — never re-sorts internally.
  - Repeats the teal column header row automatically at the top of every continuation page.
  - Right-aligns monetary amounts, wraps long descriptions & multi-line notes cleanly, alternates zebra row tint, and prints `Page X of Y` / `পৃষ্ঠা ১ / ৭` in the footer.

---

## 4. Bengali & Bilingual PDF Support (HarfBuzz OpenType — Visually Verified)

- **Native HarfBuzz OpenType Shaping (`pdf_text_shaper` + `harfbuzz_ffi`)**: Runs real **HarfBuzz 14.4.0** OpenType `GSUB` + `GPOS` shaping natively on both Windows 11 (`harfbuzz_ffi.dll`) and Android (`libharfbuzz_ffi.so` for `arm64-v8a`, `armeabi-v7a`, `x86_64`).
- **Embedded Offline Fonts**: Bundles SIL OFL 1.1 fonts (`assets/fonts/HindSiliguri-Regular.ttf`, `assets/fonts/HindSiliguri-Bold.ttf`, and `assets/fonts/PlusJakartaSans-Variable.ttf` fallback) inside the generated PDF (`/FontFile2`) with `preserveUnicodeText: true` so every PDF is 100% self-contained, searchable, and viewer-independent.
- **Full Complex-Script Support**: Renders authentic fused Bengali conjuncts (`যুক্তাক্ষর` — e.g. `সর্বোচ্চ`, `রাষ্ট্র`, `শ্রদ্ধা`, `স্বাধীনতা`, `দৃষ্টান্ত`, `কার্যক্রম`, `ব্যাংক`, `সম্পূর্ণ`, `প্রয়োজনীয়`), contextual `reph` (`র্`), pre-base & split vowel signs (`ি`, `ে`, `ৈ`, `ো`, `ৌ`), kar/mark positioning, `৳` Taka symbols, Lakh/Crore (`৳১,২৫,০০০.৫০`) & International grouping, Bengali & English numerals (`০-৯`), and mixed Bengali + English paragraphs/tables.
- **Visual Verification**: Rendered Pages 1–2 of a generated 5-page bilingual verification PDF (containing all Bengali conjunct, numeral, and mixed-script test strings) to `1400px`-wide PNGs via Windows WinRT `Windows.Data.Pdf.PdfDocument` and visually confirmed zero missing glyphs/tofu boxes, properly fused conjuncts and reph, clean Spendly SVG logo, repeated multi-page table headers, and localized `পৃষ্ঠা ১ / ৫` footers.
