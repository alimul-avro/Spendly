/// Currency definitions and exact integer minor-unit arithmetic for Spendly.
///
/// CRITICAL FINANCIAL INVARIANT:
/// Never use IEEE-754 floating-point (`double`) arithmetic for monetary storage
/// or calculation. All monetary values are stored as 64-bit integer minor units
/// (`minorUnits`, where 100 minor units = 1.00 major unit, e.g., 100 poisha = 1 BDT).
/// All exchange rates are stored as scaled integer micro-units (`rateMicros`,
/// where 1_000_000 micros = 1.000000).
class CurrencyInfo {
  final String code;
  final String symbol;
  final String nameEn;
  final String nameBn;
  final int decimalDigits;

  const CurrencyInfo({
    required this.code,
    required this.symbol,
    required this.nameEn,
    required this.nameBn,
    this.decimalDigits = 2,
  });
}

class SupportedCurrencies {
  static const bdt = CurrencyInfo(
    code: 'BDT',
    symbol: '৳',
    nameEn: 'Bangladeshi Taka',
    nameBn: 'বাংলাদেশী টাকা',
  );
  static const usd = CurrencyInfo(
    code: 'USD',
    symbol: '\$',
    nameEn: 'US Dollar',
    nameBn: 'মার্কিন ডলার',
  );
  static const eur = CurrencyInfo(
    code: 'EUR',
    symbol: '€',
    nameEn: 'Euro',
    nameBn: 'ইউরো',
  );
  static const gbp = CurrencyInfo(
    code: 'GBP',
    symbol: '£',
    nameEn: 'British Pound',
    nameBn: 'ব্রিটিশ পাউন্ড',
  );
  static const inr = CurrencyInfo(
    code: 'INR',
    symbol: '₹',
    nameEn: 'Indian Rupee',
    nameBn: 'ভারতীয় রুপি',
  );

  static const List<CurrencyInfo> all = [bdt, usd, eur, gbp, inr];

  static CurrencyInfo byCode(String code) {
    final upper = code.trim().toUpperCase();
    for (final c in all) {
      if (c.code == upper) return c;
    }
    return CurrencyInfo(
      code: upper.isEmpty ? 'BDT' : upper,
      symbol: upper.isEmpty ? '৳' : upper,
      nameEn: upper,
      nameBn: upper,
    );
  }
}

/// Exact integer-based currency conversion utilities.
class MoneyMath {
  static const int rateScale = 1000000; // 1.000000

  /// Converts [amountMinor] using [rateMicros] (scaled by 1,000,000)
  /// with exact BigInt intermediate multiplication and half-up rounding.
  static int convertMinor({
    required int amountMinor,
    required int rateMicros,
  }) {
    if (rateMicros <= 0) {
      throw ArgumentError.value(rateMicros, 'rateMicros', 'Must be positive');
    }
    if (amountMinor == 0) return 0;
    final sign = amountMinor < 0 ? -1 : 1;
    final absAmount = BigInt.from(amountMinor.abs());
    final rate = BigInt.from(rateMicros);
    final scale = BigInt.from(rateScale);
    final half = BigInt.from(rateScale ~/ 2);
    final converted = ((absAmount * rate) + half) ~/ scale;
    return sign * converted.toInt();
  }

  /// Parses a decimal rate string such as "120.50" or "0.008333" into
  /// integer micro-units (1.0 -> 1_000_000) without floating-point errors.
  static int? parseRateToMicros(String input) {
    final cleaned = _normalizeDigits(input).trim().replaceAll(',', '');
    if (cleaned.isEmpty) return null;
    final match = RegExp(r'^(\d+)(?:\.(\d+))?$').firstMatch(cleaned);
    if (match == null) return null;
    final whole = int.tryParse(match.group(1)!);
    if (whole == null) return null;
    final fracRaw = match.group(2) ?? '';
    final fracPadded = (fracRaw.length >= 6)
        ? fracRaw.substring(0, 6)
        : fracRaw.padRight(6, '0');
    final frac = int.parse(fracPadded);
    final total = whole * rateScale + frac;
    return total > 0 ? total : null;
  }

  /// Formats [rateMicros] as a clean decimal string (e.g. 120500000 -> "120.50").
  static String formatRateMicros(int rateMicros, {int minDecimals = 2}) {
    final whole = rateMicros ~/ rateScale;
    final frac = (rateMicros % rateScale).toString().padLeft(6, '0');
    var trimmed = frac.replaceFirst(RegExp(r'0+$'), '');
    if (trimmed.length < minDecimals) {
      trimmed = trimmed.padRight(minDecimals, '0');
    }
    return trimmed.isEmpty ? '$whole' : '$whole.$trimmed';
  }

  /// Computes a percentage in basis points (10000 = 100.00%) using exact integer math.
  /// Returns 0 when [denominator] <= 0.
  static int percentBasisPoints({
    required int numerator,
    required int denominator,
  }) {
    if (denominator <= 0) return 0;
    final sign = numerator < 0 ? -1 : 1;
    final numBig = BigInt.from(numerator.abs()) * BigInt.from(10000);
    final denBig = BigInt.from(denominator);
    final half = denBig ~/ BigInt.two;
    return sign * ((numBig + half) ~/ denBig).toInt();
  }

  static String _normalizeDigits(String s) {
    const bn = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
    var out = s;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(bn[i], i.toString());
    }
    return out;
  }
}
