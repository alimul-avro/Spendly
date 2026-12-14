import '../../domain/models/models.dart';

/// Typed bilingual localization resources (English & Bengali) for Spendly.
/// Works 100% offline with zero unreliable runtime string replacement.
/// Numeral script (`en` vs `bn`) is controlled independently via `AppSettingsState`.
class AppStrings {
  final String langCode;

  const AppStrings(this.langCode);

  bool get isBn => langCode == 'bn';

  String _t(String en, String bn) => isBn ? bn : en;

  // Brand
  String get appName => 'Spendly';
  String get motto => _t('Manage Money. Find Your Balance.', 'অর্থ ব্যবস্থাপনায় সঠিক ভারসাম্য।');
  String get offlineBadge => _t('Offline-First • SQLite', 'অফলাইন-ফার্স্ট • লোকাল ডেটাবেস');

  // Primary Navigation (9 Windows / 5 Android)
  String get navDashboard => _t('Dashboard', 'ড্যাশবোর্ড');
  String get navHome => _t('Home', 'হোম');
  String get navTransactions => _t('Transactions', 'লেনদেনসমূহ');
  String get navLedger => _t('Ledger', 'খাতা');
  String get navAdd => _t('Add', 'যোগ করুন');
  String get navAccounts => _t('Accounts', 'অ্যাকাউন্ট');
  String get navCategories => _t('Categories', 'ক্যাটাগরি');
  String get navBudgets => _t('Budgets', 'বাজেট');
  String get navSavingsGoals => _t('Savings Goals', 'সঞ্চয় লক্ষ্য');
  String get navOverview => _t('Financial Overview', 'আর্থিক সারসংক্ষেপ');
  String get navDataManagement => _t('Data Management', 'ডেটা ব্যবস্থাপনা');
  String get navSettings => _t('Settings', 'সেটিংস');
  String get navMore => _t('More', 'আরও');

  // Transaction Types
  String get income => _t('Income', 'আয়');
  String get expense => _t('Expense', 'ব্যয়');
  String get transfer => _t('Transfer', 'ট্রান্সফার');
  String get refund => _t('Refund', 'রিফান্ড');
  String get all => _t('All', 'সকল');

  String txTypeLabel(TransactionType type) {
    switch (type) {
      case TransactionType.income:
        return income;
      case TransactionType.expense:
        return expense;
      case TransactionType.transferOut:
        return _t('Transfer Out', 'ট্রান্সফার (প্রদান)');
      case TransactionType.transferIn:
        return _t('Transfer In', 'ট্রান্সফার (গ্রহণ)');
      case TransactionType.refund:
        return refund;
    }
  }

  String accountTypeLabel(AccountType type) {
    switch (type) {
      case AccountType.cash:
        return _t('Cash', 'নগদ');
      case AccountType.bank:
        return _t('Bank Account', 'ব্যাংক অ্যাকাউন্ট');
      case AccountType.mfs:
        return _t('Mobile Wallet (MFS)', 'মোবাইল ওয়ালেট');
      case AccountType.savings:
        return _t('Savings Vault', 'সঞ্চয় অ্যাকাউন্ট');
      case AccountType.custom:
        return _t('Custom Account', 'অন্যান্য অ্যাকাউন্ট');
    }
  }

  // Dashboard & KPIs
  String get totalBalance => _t('Total Active Balance', 'মোট সক্রিয় ব্যালেন্স');
  String get netWorth => _t('Total Net Worth', 'মোট নিট সম্পদ');
  String get monthlyIncome => _t('Income', 'আয়');
  String get monthlyExpenses => _t('Net Expenses', 'নিট ব্যয়');
  String get netSavings => _t('Net Savings', 'নিট সঞ্চয়');
  String get savingsRate => _t('Savings Rate', 'সঞ্চয় হার');
  String get incomeVsExpense => _t('Income vs Expense Trend', 'আয় বনাম ব্যয় প্রবণতা');
  String get spendingByCategory => _t('Spending by Category', 'খাতওয়ারী ব্যয়');
  String get recentTransactions => _t('Recent Transactions', 'সাম্প্রতিক লেনদেন');
  String get accountsOverview => _t('Accounts & Wallets', 'অ্যাকাউন্ট ও ওয়ালেট');
  String get budgetProgress => _t('Budget Progress', 'বাজেট অগ্রগতি');
  String get savingsGoalProgress => _t('Savings Goals', 'সঞ্চয় লক্ষ্যমাত্রা');
  String get viewAll => _t('View All', 'সব দেখুন');
  String get noDataYet => _t('No records yet', 'এখনো কোনো তথ্য নেই');
  String get emptyDashboardHint => _t(
        'Create your first account and log a transaction to start tracking your balance.',
        'আপনার হিসাব শুরু করতে প্রথমে একটি অ্যাকাউন্ট তৈরি করুন এবং লেনদেন যোগ করুন।',
      );

  // Actions & Forms
  String get addTransaction => _t('Add Transaction', 'লেনদেন যোগ করুন');
  String get editTransaction => _t('Edit Transaction', 'লেনদেন সম্পাদনা');
  String get addAccount => _t('Add Account', 'নতুন অ্যাকাউন্ট');
  String get addCategory => _t('Add Category', 'নতুন ক্যাটাগরি');
  String get addSubcategory => _t('Add Subcategory', 'সাব-ক্যাটাগরি যোগ করুন');
  String get addBudget => _t('Add Budget', 'নতুন বাজেট');
  String get addGoal => _t('Add Savings Goal', 'নতুন সঞ্চয় লক্ষ্য');
  String get addContribution => _t('Contribute', 'জমা দিন');
  String get addRecurring => _t('Add Recurring Rule', 'নিয়মিত লেনদেন যোগ করুন');
  String get save => _t('Save', 'সংরক্ষণ করুন');
  String get cancel => _t('Cancel', 'বাতিল');
  String get delete => _t('Delete', 'মুছে ফেলুন');
  String get archive => _t('Archive', 'আর্কাইভ');
  String get unarchive => _t('Restore', 'সক্রিয় করুন');
  String get duplicate => _t('Duplicate', 'অনুলিপি');
  String get search => _t('Search transactions...', 'লেনদেন খুঁজুন...');
  String get amount => _t('Amount', 'পরিমাণ');
  String get account => _t('Account', 'অ্যাকাউন্ট');
  String get fromAccount => _t('From Account', 'উৎস অ্যাকাউন্ট');
  String get toAccount => _t('To Account', 'গন্তব্য অ্যাকাউন্ট');
  String get category => _t('Category', 'ক্যাটাগরি');
  String get subcategory => _t('Subcategory', 'সাব-ক্যাটাগরি');
  String get date => _t('Date', 'তারিখ');
  String get description => _t('Description', 'বিবরণ');
  String get notes => _t('Notes (optional)', 'নোট (ঐচ্ছিক)');
  String get currency => _t('Currency', 'মুদ্রা');
  String get openingBalance => _t('Opening Balance', 'প্রারম্ভিক ব্যালেন্স');
  String get exchangeRate => _t('Exchange Rate', 'বিনিময় হার');
  String get transferFee => _t('Transfer Fee (optional)', 'ট্রান্সফার ফি (ঐচ্ছিক)');

  // Sub-views & Tabs
  String get listView => _t('List', 'তালিকা');
  String get calendarView => _t('Calendar', 'ক্যালেন্ডার');
  String get recurringRules => _t('Recurring', 'নিয়মিত');
  String get monthlyOverview => _t('Monthly Overview', 'মাসিক সারসংক্ষেপ');
  String get yearlyOverview => _t('Yearly Overview', 'বার্ষিক সারসংক্ষেপ');
  String get reportsAnalytics => _t('Reports & Analytics', 'রিপোর্ট ও অ্যানালিটিক্স');
  String get localBackupRestore => _t('Local Backup & Restore', 'লোকাল ব্যাকআপ ও রিস্টোর');
  String get pdfReports => _t('PDF Reports', 'পিডিএফ রিপোর্ট');
  String get csvImportExport => _t('CSV Import & Export', 'সিএসভি ইমপোর্ট ও এক্সপোর্ট');
  String get xlsxImportExport => _t('XLSX Import & Export', 'এক্সেল ইমপোর্ট ও এক্সপোর্ট');
  String get exportCurrentViewPdf => _t('Export Current View as PDF', 'বর্তমান তালিকা পিডিএফ করুন');
  String get firstDayOfWeek => _t('First Day of Week', 'সপ্তাহের প্রথম দিন');
  String get sortedBy => _t('Sorted by', 'সাজানো হয়েছে');
  String get clearAllFilters => _t('Clear All Filters', 'সব ফিল্টার মুছুন');

  // Settings
  String get appearance => _t('Appearance & Liquid Glass', 'থিম ও লিকুইড গ্লাস');
  String get lightGlass => _t('Light Glass', 'লাইট গ্লাস');
  String get darkGlass => _t('Dark Glass', 'ডার্ক গ্লাস');
  String get systemTheme => _t('System', 'সিস্টেম');
  String get lowGpuFallback => _t('Low-GPU Solid Surface Mode', 'লো-জিপিইউ সলিড সারফেস মোড');
  String get reducedMotion => _t('Reduced Motion', 'কম অ্যানিমেশন');
  String get languageAndNumerals => _t('Language & Numerals', 'ভাষা ও সংখ্যা');
  String get interfaceLanguage => _t('Interface Language', 'অ্যাপের ভাষা');
  String get numeralStyle => _t('Numeral Script', 'সংখ্যার ধরন');
  String get englishNumerals => _t('English (1,25,450)', 'ইংরেজি (1,25,450)');
  String get bengaliNumerals => _t('Bengali (১,২৫,৪৫০)', 'বাংলা (১,২৫,৪৫০)');
  String get currencyAndRates => _t('Currency & Exchange Rates', 'মুদ্রা ও বিনিময় হার');
  String get reportingCurrency => _t('Reporting Currency', 'রিপোর্টিং মুদ্রা');
  String get numberGrouping => _t('Number Grouping', 'সংখ্যা বিন্যাস');
  String get lakhCrore => _t('Bangladeshi (Lakh / Crore)', 'বাংলাদেশী (লাখ / কোটি)');
  String get internationalGrouping => _t('International (Million)', 'আন্তর্জাতিক (মিলিয়ন)');

  String monthName(int month) {
    const en = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    const bn = [
      '', 'জানু', 'ফেব্রু', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
      'জুলাই', 'আগস্ট', 'সেপ্টে', 'অক্টো', 'নভে', 'ডিসে',
    ];
    if (month < 1 || month > 12) return '';
    return isBn ? bn[month] : en[month];
  }
}
