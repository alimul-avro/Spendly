import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money/money_formatter.dart';
import '../../providers/spendly_providers.dart';

/// Displays an exact integer minor-unit amount with tabular numerals,
/// Bangladeshi Lakh/Crore or International grouping, and independent EN/BN digits.
class MoneyText extends ConsumerWidget {
  final int amountMinor;
  final String currencyCode;
  final TextStyle? style;
  final bool showSign;
  final bool showDecimals;
  final bool compact;
  final TextAlign? textAlign;

  const MoneyText({
    super.key,
    required this.amountMinor,
    required this.currencyCode,
    this.style,
    this.showSign = false,
    this.showDecimals = true,
    this.compact = false,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final formatted = compact
        ? MoneyFormatter.formatCompact(
            amountMinor: amountMinor,
            currencyCode: currencyCode,
            grouping: settings.groupingStyle,
            script: settings.numeralScript,
          )
        : MoneyFormatter.format(
            amountMinor: amountMinor,
            currencyCode: currencyCode,
            grouping: settings.groupingStyle,
            script: settings.numeralScript,
            showDecimals: showDecimals,
            showSign: showSign,
          );

    final baseStyle = (style ?? const TextStyle(fontSize: 14)).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Text(
      formatted,
      style: baseStyle,
      textAlign: textAlign,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class SpendlyIcons {
  static IconData fromKey(String key) {
    switch (key) {
      case 'work':
        return Icons.work_outline_rounded;
      case 'laptop':
        return Icons.laptop_mac_rounded;
      case 'store':
        return Icons.storefront_rounded;
      case 'trending_up':
        return Icons.trending_up_rounded;
      case 'card_giftcard':
        return Icons.card_giftcard_rounded;
      case 'account_balance_wallet':
        return Icons.account_balance_wallet_outlined;
      case 'account_balance':
        return Icons.account_balance_rounded;
      case 'smartphone':
        return Icons.smartphone_rounded;
      case 'payments':
        return Icons.payments_outlined;
      case 'savings':
      case 'shield':
        return Icons.savings_outlined;
      case 'home':
        return Icons.home_outlined;
      case 'shopping_cart':
        return Icons.shopping_cart_outlined;
      case 'restaurant':
        return Icons.restaurant_outlined;
      case 'directions_car':
        return Icons.directions_car_outlined;
      case 'bolt':
        return Icons.bolt_rounded;
      case 'local_hospital':
        return Icons.local_hospital_outlined;
      case 'school':
        return Icons.school_outlined;
      case 'shopping_bag':
        return Icons.shopping_bag_outlined;
      case 'family_restroom':
        return Icons.family_restroom_rounded;
      case 'flight':
        return Icons.flight_takeoff_rounded;
      default:
        return Icons.category_outlined;
    }
  }

  static Color parseHex(String hex, {Color fallback = const Color(0xFF10B981)}) {
    final clean = hex.replaceAll('#', '').trim();
    if (clean.length == 6) {
      final v = int.tryParse('FF$clean', radix: 16);
      if (v != null) return Color(v);
    } else if (clean.length == 8) {
      final v = int.tryParse(clean, radix: 16);
      if (v != null) return Color(v);
    }
    return fallback;
  }
}
