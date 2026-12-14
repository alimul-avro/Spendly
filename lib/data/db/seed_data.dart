import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Seeds ONLY structural defaults (bilingual categories & initial settings).
/// Strictly obeys Production Rule 11: NEVER seeds fake user transactions,
/// fake balances, or fake accounts in production.
class SpendlySeedData {
  static Future<void> seedDefaultsIfNeeded(Database db) async {
    final catCount =
        (await db.rawQuery('SELECT COUNT(*) as c FROM categories')).first['c']
            as int;
    if (catCount > 0) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final batch = db.batch();

    final defaultCategories = [
      // Income Categories
      ('cat_salary', 'Salary & Payroll', 'বেতন ও ভাতা', 'income', '#10B981', 'work', 1),
      ('cat_freelance', 'Freelance & Consulting', 'ফ্রিল্যান্সিং', 'income', '#2DD4BF', 'laptop', 2),
      ('cat_business', 'Business Income', 'ব্যবসায়িক আয়', 'income', '#059669', 'store', 3),
      ('cat_investment', 'Investments & Dividends', 'বিনিয়োগ ও লভ্যাংশ', 'income', '#3B82F6', 'trending_up', 4),
      ('cat_gift', 'Gifts & Bonuses', 'উপহার ও বোনাস', 'income', '#F59E0B', 'card_giftcard', 5),
      ('cat_other_inc', 'Other Income', 'অন্যান্য আয়', 'income', '#6366F1', 'account_balance_wallet', 6),

      // Expense Categories
      ('cat_housing', 'Housing & Rent', 'বাড়ি ভাড়া ও আবাসন', 'expense', '#0F766E', 'home', 1),
      ('cat_groceries', 'Groceries & Bazar', 'বাজার ও মুদি', 'expense', '#10B981', 'shopping_cart', 2),
      ('cat_food', 'Dining & Tea', 'খাবার ও রেস্তোরাঁ', 'expense', '#F59E0B', 'restaurant', 3),
      ('cat_transport', 'Transport & Fuel', 'যাতায়াত ও জ্বালানি', 'expense', '#3B82F6', 'directions_car', 4),
      ('cat_utilities', 'Utilities, Gas & Net', 'বিদ্যুৎ, গ্যাস ও ইন্টারনেট', 'expense', '#8B5CF6', 'bolt', 5),
      ('cat_health', 'Healthcare & Medicine', 'চিকিৎসা ও ঔষধ', 'expense', '#EF4444', 'local_hospital', 6),
      ('cat_education', 'Education & Books', 'শিক্ষা ও বই', 'expense', '#06B6D4', 'school', 7),
      ('cat_shopping', 'Shopping & Apparel', 'কেনাকাটা ও পোশাক', 'expense', '#EC4899', 'shopping_bag', 8),
      ('cat_family', 'Family & Remittance', 'পরিবার ও সহায়তা', 'expense', '#14B8A6', 'family_restroom', 9),
      ('cat_other_exp', 'Other Expenses', 'অন্যান্য ব্যয়', 'expense', '#64748B', 'category', 10),
    ];

    for (final c in defaultCategories) {
      batch.insert('categories', {
        'id': c.$1,
        'name_en': c.$2,
        'name_bn': c.$3,
        'kind': c.$4,
        'color_hex': c.$5,
        'icon_key': c.$6,
        'sort_order': c.$7,
        'is_archived': 0,
        'created_at': now,
      });
    }

    // Default baseline offline reference exchange rates to BDT (user-editable anytime)
    final baselineRates = [
      ('rate_usd_bdt', 'USD', 'BDT', 120000000, 'Default reference rate (editable)'),
      ('rate_eur_bdt', 'EUR', 'BDT', 130000000, 'Default reference rate (editable)'),
      ('rate_gbp_bdt', 'GBP', 'BDT', 152000000, 'Default reference rate (editable)'),
      ('rate_inr_bdt', 'INR', 'BDT', 1420000, 'Default reference rate (editable)'),
    ];

    for (final r in baselineRates) {
      batch.insert('exchange_rates', {
        'id': r.$1,
        'from_currency': r.$2,
        'to_currency': r.$3,
        'rate_micros': r.$4,
        'effective_date': now,
        'note': r.$5,
        'created_at': now,
      });
    }

    await batch.commit(noResult: true);
  }
}
