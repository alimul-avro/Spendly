import 'currency.dart';

enum NumberGroupingStyle {
  lakhCrore, // Bangladeshi / South Asian: 1,25,450.00
  international, // Standard Million: 125,450.00
}

enum NumeralScript {
  english, // 0123456789
  bengali, // ০১২৩৪৫৬৭৮৯
}

/// Locale-aware, exact integer monetary formatter and parser for Spendly.
/// Supports English and Bengali digits independently of the interface language,
/// as well as Bangladeshi Lakh/Crore and International grouping conventions.
class MoneyFormatter {
  static const List<String> _bnDigits = [
    '০',
    '১',
    '২',
    '৩',
    '৪',
    '৫',
    '৬',
    '৭',
    '৮',
    '৯',
  ];

  /// Converts ASCII digits in [text] into Bengali numerals when [script] is Bengali.
  static String localizeDigits(String text, NumeralScript script) {
    if (script == NumeralScript.english) return text;
    final buffer = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        buffer.write(_bnDigits[code - 48]);
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  /// Normalizes Bengali digits back to ASCII digits for parsing.
  static String toAsciiDigits(String text) {
    var result = text;
    for (var i = 0; i < _bnDigits.length; i++) {
      result = result.replaceAll(_bnDigits[i], '$i');
    }
    return result;
  }

  /// Formats [amountMinor] (integer minor units, e.g. 48250000 -> "৳ 4,82,500.00").
  static String format({
    required int amountMinor,
    required String currencyCode,
    NumberGroupingStyle grouping = NumberGroupingStyle.lakhCrore,
    NumeralScript script = NumeralScript.english,
    bool showDecimals = true,
    bool showSign = false,
  }) {
    final info = SupportedCurrencies.byCode(currencyCode);
    final isNeg = amountMinor < 0;
    final absVal = amountMinor.abs();
    final whole = absVal ~/ 100;
    final frac = absVal % 100;

    final groupedWhole = _groupInteger(whole.toString(), grouping);
    final numberPart = showDecimals
        ? '$groupedWhole.${frac.toString().padLeft(2, '0')}'
        : groupedWhole;

    final signPrefix = isNeg
        ? '−'
        : (showSign && amountMinor > 0 ? '+' : '');

    final raw = '$signPrefix${info.symbol}\u00A0$numberPart';
    return localizeDigits(raw, script);
  }

  /// Formats a percentage from basis points (e.g., 4420 -> "44.2%").
  static String formatBasisPointsPercent(
    int basisPoints, {
    NumeralScript script = NumeralScript.english,
  }) {
    final isNeg = basisPoints < 0;
    final absBp = basisPoints.abs();
    final whole = absBp ~/ 100;
    final tenths = ((absBp % 100) + 5) ~/ 10;
    final adjWhole = tenths == 10 ? whole + 1 : whole;
    final adjTenths = tenths == 10 ? 0 : tenths;
    final sign = isNeg ? '−' : '';
    return localizeDigits('$sign$adjWhole.$adjTenths%', script);
  }

  /// Formats a compact amount for chart axes (e.g., 1,25,000 -> "৳1.25L" or "৳125k").
  static String formatCompact({
    required int amountMinor,
    required String currencyCode,
    NumberGroupingStyle grouping = NumberGroupingStyle.lakhCrore,
    NumeralScript script = NumeralScript.english,
  }) {
    final info = SupportedCurrencies.byCode(currencyCode);
    final isNeg = amountMinor < 0;
    final absMajor = amountMinor.abs() ~/ 100;
    final sign = isNeg ? '−' : '';

    String valueStr;
    if (grouping == NumberGroupingStyle.lakhCrore) {
      if (absMajor >= 10000000) {
        final croreTenths = (absMajor * 10) ~/ 10000000;
        valueStr = '${croreTenths ~/ 10}.${croreTenths % 10}Cr';
      } else if (absMajor >= 100000) {
        final lakhTenths = (absMajor * 10) ~/ 100000;
        valueStr = '${lakhTenths ~/ 10}.${lakhTenths % 10}L';
      } else if (absMajor >= 1000) {
        final kTenths = (absMajor * 10) ~/ 1000;
        valueStr = '${kTenths ~/ 10}.${kTenths % 10}k';
      } else {
        valueStr = '$absMajor';
      }
    } else {
      if (absMajor >= 1000000) {
        final mTenths = (absMajor * 10) ~/ 1000000;
        valueStr = '${mTenths ~/ 10}.${mTenths % 10}M';
      } else if (absMajor >= 1000) {
        final kTenths = (absMajor * 10) ~/ 1000;
        valueStr = '${kTenths ~/ 10}.${kTenths % 10}k';
      } else {
        valueStr = '$absMajor';
      }
    }
    return localizeDigits('$sign${info.symbol}$valueStr', script);
  }

  /// Parses a user-entered monetary string (including Bengali digits and optional
  /// inline +/- expressions like "1200 + 450.50") into exact minor units.
  /// Returns null if invalid or empty.
  static int? parseToMinorUnits(String input, {bool allowNegative = false}) {
    var cleaned = toAsciiDigits(input)
        .replaceAll(RegExp(r'[৳\$€£₹,\s\u00A0]'), '')
        .replaceAll('−', '-');
    if (cleaned.isEmpty) return null;

    // Evaluate simple additive expression (e.g., "1200+450.50-100") with exact integer math.
    final tokens = <String>[];
    final buf = StringBuffer();
    for (var i = 0; i < cleaned.length; i++) {
      final ch = cleaned[i];
      if ((ch == '+' || ch == '-') && i > 0) {
        tokens.add(buf.toString());
        buf.clear();
        buf.write(ch);
      } else {
        buf.write(ch);
      }
    }
    if (buf.isNotEmpty) tokens.add(buf.toString());

    var totalMinor = 0;
    for (final tok in tokens) {
      final parsed = _parseSingleMinor(tok);
      if (parsed == null) return null;
      totalMinor += parsed;
    }

    if (!allowNegative && totalMinor < 0) return null;
    return totalMinor;
  }

  static int? _parseSingleMinor(String token) {
    final match = RegExp(r'^([+-])?(\d+)(?:\.(\d{0,2})\d*)?$').firstMatch(token);
    if (match == null) return null;
    final sign = match.group(1) == '-' ? -1 : 1;
    final whole = int.tryParse(match.group(2)!);
    if (whole == null) return null;
    final fracRaw = match.group(3) ?? '';
    final frac = fracRaw.isEmpty
        ? 0
        : int.parse(fracRaw.padRight(2, '0'));
    return sign * (whole * 100 + frac);
  }

  static String _groupInteger(String digits, NumberGroupingStyle style) {
    if (digits.length <= 3) return digits;
    if (style == NumberGroupingStyle.international) {
      final buf = StringBuffer();
      for (var i = 0; i < digits.length; i++) {
        if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
        buf.write(digits[i]);
      }
      return buf.toString();
    }

    // Bangladeshi / South Asian Lakh-Crore grouping:
    // Last 3 digits, then groups of 2 digits (e.g. 12,34,56,789).
    final lastThree = digits.substring(digits.length - 3);
    final rest = digits.substring(0, digits.length - 3);
    final buf = StringBuffer();
    for (var i = 0; i < rest.length; i++) {
      if (i > 0 && (rest.length - i) % 2 == 0) buf.write(',');
      buf.write(rest[i]);
    }
    buf.write(',');
    buf.write(lastThree);
    return buf.toString();
  }
}
