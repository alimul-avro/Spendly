import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/spendly_theme.dart';
import '../../providers/spendly_providers.dart';
import '../screens/accounts/accounts_screen.dart';
import '../screens/budgets/budgets_screen.dart';
import '../screens/categories/categories_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/data_management/data_management_screen.dart';
import '../screens/overview/financial_overview_screen.dart';
import '../screens/savings_goals/savings_goals_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/transactions/add_transaction_sheet.dart';
import '../screens/transactions/transactions_screen.dart';
import 'glass_surface.dart';
import 'money_text.dart';
import 'spendly_logo.dart';

/// Adaptive Cross-Platform Liquid Glass Shell for Spendly.
///
/// - **Windows 11 Desktop (`width >= 840`)**:
///   9 primary destinations in a floating collapsible glass sidebar rail
///   (`Ctrl+B` collapse, `Ctrl+N` Add Transaction, `Alt+1..9` navigate).
/// - **Android 15 Mobile (`width < 840`)**:
///   5-destination floating glass pill bottom dock (`Home`, `Ledger`, center
///   elevated `+ Add`, `Budgets`, `More` hub exposing Accounts, Categories,
///   Savings Goals, Financial Overview, Data Management, and Settings).
class SpendlyAppShell extends ConsumerStatefulWidget {
  const SpendlyAppShell({super.key});

  @override
  ConsumerState<SpendlyAppShell> createState() => _SpendlyAppShellState();
}

class _SpendlyAppShellState extends ConsumerState<SpendlyAppShell> {
  /// 0..8 correspond to the 9 consolidated Windows destinations:
  /// 0 Dashboard, 1 Transactions, 2 Accounts, 3 Categories, 4 Budgets,
  /// 5 Savings Goals, 6 Financial Overview, 7 Data Management, 8 Settings.
  /// 9 is the Android-only "More" Hub menu.
  int _selectedDest = 0;
  bool _sidebarCollapsed = false;

  void _navigateTo(int dest) => setState(() => _selectedDest = dest);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 840;
    final settings = ref.watch(appSettingsProvider);
    final dataAsync = ref.watch(spendlyDataProvider);

    final shell = SpendlyAmbientCanvas(
      lowGpuSolidMode: settings.lowGpuSolidMode,
      child: dataAsync.when(
        loading: () => const Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(child: CircularProgressIndicator()),
        ),
        error: (err, _) => Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(
            child: GlassSurface(
              lowGpuSolidMode: settings.lowGpuSolidMode,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text('Database initialization error: $err'),
              ),
            ),
          ),
        ),
        data: (_) => isDesktop
            ? _buildDesktopLayout(context)
            : _buildMobileLayout(context),
      ),
    );

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            setState(() => _sidebarCollapsed = !_sidebarCollapsed),
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
            showAddTransactionModal(context),
        const SingleActivator(LogicalKeyboardKey.digit1, alt: true): () =>
            _navigateTo(0),
        const SingleActivator(LogicalKeyboardKey.digit2, alt: true): () =>
            _navigateTo(1),
        const SingleActivator(LogicalKeyboardKey.digit3, alt: true): () =>
            _navigateTo(2),
        const SingleActivator(LogicalKeyboardKey.digit4, alt: true): () =>
            _navigateTo(3),
        const SingleActivator(LogicalKeyboardKey.digit5, alt: true): () =>
            _navigateTo(4),
        const SingleActivator(LogicalKeyboardKey.digit6, alt: true): () =>
            _navigateTo(5),
        const SingleActivator(LogicalKeyboardKey.digit7, alt: true): () =>
            _navigateTo(6),
        const SingleActivator(LogicalKeyboardKey.digit8, alt: true): () =>
            _navigateTo(7),
        const SingleActivator(LogicalKeyboardKey.digit9, alt: true): () =>
            _navigateTo(8),
      },
      child: Focus(autofocus: true, child: shell),
    );
  }

  List<(int id, IconData icon, String label)> _desktopDestinations() {
    final s = ref.watch(appStringsProvider);
    return [
      (0, Icons.dashboard_outlined, s.navDashboard),
      (1, Icons.swap_horiz_rounded, s.navTransactions),
      (2, Icons.account_balance_wallet_outlined, s.navAccounts),
      (3, Icons.category_outlined, s.navCategories),
      (4, Icons.pie_chart_outline_rounded, s.navBudgets),
      (5, Icons.savings_outlined, s.navSavingsGoals),
      (6, Icons.insights_rounded, s.navOverview),
      (7, Icons.import_export_rounded, s.navDataManagement),
      (8, Icons.settings_outlined, s.navSettings),
    ];
  }

  Widget _buildActiveScreen() {
    switch (_selectedDest) {
      case 0:
        return DashboardScreen(
          onOpenAccounts: () => _navigateTo(2),
          onOpenTransactions: () => _navigateTo(1),
          onOpenBudgets: () => _navigateTo(4),
          onOpenGoals: () => _navigateTo(5),
        );
      case 1:
        return const TransactionsScreen();
      case 2:
        return const AccountsScreen();
      case 3:
        return const CategoriesScreen();
      case 4:
        return const BudgetsScreen();
      case 5:
        return const SavingsGoalsScreen();
      case 6:
        return const FinancialOverviewScreen();
      case 7:
        return const DataManagementScreen();
      case 8:
        return const SettingsScreen();
      default:
        return _buildMobileMoreHub(context);
    }
  }

  String _currentScreenTitle() {
    final s = ref.watch(appStringsProvider);
    switch (_selectedDest) {
      case 0:
        return s.navDashboard;
      case 1:
        return s.navTransactions;
      case 2:
        return s.navAccounts;
      case 3:
        return s.navCategories;
      case 4:
        return s.navBudgets;
      case 5:
        return s.navSavingsGoals;
      case 6:
        return s.navOverview;
      case 7:
        return s.navDataManagement;
      case 8:
        return s.navSettings;
      default:
        return s.navMore;
    }
  }

  // ---------------------------------------------------------------------------
  // WINDOWS 11 DESKTOP LAYOUT (Floating Glass Collapsible Sidebar)
  // ---------------------------------------------------------------------------

  Widget _buildDesktopLayout(BuildContext context) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = ref.watch(appSettingsProvider);
    final wealth = ref.watch(wealthSummaryProvider);
    final dests = _desktopDestinations();
    final effectiveDest = _selectedDest == 9 ? 0 : _selectedDest;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // Floating Tier-1 Liquid Glass Collapsible Sidebar Rail
            AnimatedContainer(
              duration: settings.reducedMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              width: _sidebarCollapsed ? 74 : 232,
              child: GlassSurface(
                tier: GlassTier.shell,
                lowGpuSolidMode: settings.lowGpuSolidMode,
                padding: const EdgeInsets.all(10),
                borderRadius: 18,
                child: Column(
                  children: [
                    // Brand Logo Header + Collapse Button
                    Row(
                      mainAxisAlignment: _sidebarCollapsed
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.spaceBetween,
                      children: [
                        if (!_sidebarCollapsed)
                          const Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: SpendlyLogo(size: 26, showWordmark: true),
                            ),
                          )
                        else
                          const SpendlyLogo(size: 28),
                        if (!_sidebarCollapsed)
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            tooltip: 'Collapse Sidebar (Ctrl+B)',
                            icon: Icon(Icons.menu_open_rounded,
                                size: 20, color: g.textSecondary),
                            onPressed: () => setState(
                                () => _sidebarCollapsed = !_sidebarCollapsed),
                          ),
                      ],
                    ),
                    if (_sidebarCollapsed)
                      IconButton(
                        tooltip: 'Expand Sidebar (Ctrl+B)',
                        icon: Icon(Icons.chevron_right_rounded,
                            size: 20, color: g.textSecondary),
                        onPressed: () => setState(
                            () => _sidebarCollapsed = !_sidebarCollapsed),
                      ),
                    const SizedBox(height: 10),

                    // Quick + Add Transaction CTA
                    SizedBox(
                      width: double.infinity,
                      child: _sidebarCollapsed
                          ? IconButton.filled(
                              style: IconButton.styleFrom(
                                backgroundColor: g.ctaPrimaryBg,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => showAddTransactionModal(context),
                              icon: const Icon(Icons.add_rounded),
                              tooltip: '${s.addTransaction} (Ctrl+N)',
                            )
                          : FilledButton.icon(
                              onPressed: () => showAddTransactionModal(context),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: Text(s.addTransaction),
                            ),
                    ),
                    const SizedBox(height: 12),

                    // 9 Primary Destinations
                    Expanded(
                      child: ListView(
                        children: [
                          for (final d in dests)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: _sidebarTile(
                                icon: d.$2,
                                label: d.$3,
                                selected: effectiveDest == d.$1,
                                collapsed: _sidebarCollapsed,
                                onTap: () => _navigateTo(d.$1),
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Offline-First Footer Indicator
                    if (!_sidebarCollapsed)
                      DataWell(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: g.incomeColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.offlineBadge,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: g.textSecondary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Right Main Workspace
            Expanded(
              child: Column(
                children: [
                  // Floating Tier-1 Workspace Top Bar
                  GlassSurface(
                    tier: GlassTier.shell,
                    lowGpuSolidMode: settings.lowGpuSolidMode,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 12),
                    borderRadius: 18,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _currentScreenTitle(),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: g.textPrimary,
                                ),
                              ),
                              Text(
                                s.motto,
                                style: TextStyle(
                                    fontSize: 11.5, color: g.textMuted),
                              ),
                            ],
                          ),
                        ),
                        if (wealth != null)
                          DataWell(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${s.totalBalance}: ',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: g.textSecondary,
                                  ),
                                ),
                                MoneyText(
                                  amountMinor: wealth.totalActiveBalanceMinor,
                                  currencyCode: wealth.reportingCurrency,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: g.incomeColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(child: _buildActiveScreen()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sidebarTile({
    required IconData icon,
    required String label,
    required bool selected,
    required bool collapsed,
    required VoidCallback onTap,
  }) {
    final g = context.glass;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: collapsed ? 0 : 12,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: selected ? g.ctaPrimaryBg : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment:
                collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 19,
                color: selected ? Colors.white : g.textSecondary,
              ),
              if (!collapsed) ...[
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? Colors.white : g.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ANDROID 15 MOBILE LAYOUT (5-Tab Floating Glass Pill Bottom Dock + More Hub)
  // ---------------------------------------------------------------------------

  Widget _buildMobileLayout(BuildContext context) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = ref.watch(appSettingsProvider);

    final isSubPageInMore = _selectedDest == 2 ||
        _selectedDest == 3 ||
        _selectedDest == 5 ||
        _selectedDest == 6 ||
        _selectedDest == 7 ||
        _selectedDest == 8;

    return PopScope(
      canPop: _selectedDest == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (isSubPageInMore) {
            _navigateTo(9); // Back to More hub
          } else {
            _navigateTo(0); // Back to Home
          }
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              // Floating Mobile Glass Top App Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: GlassSurface(
                  tier: GlassTier.shell,
                  lowGpuSolidMode: settings.lowGpuSolidMode,
                  borderRadius: 18,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      if (isSubPageInMore)
                        IconButton(
                          icon: const Icon(Icons.arrow_back_rounded, size: 20),
                          onPressed: () => _navigateTo(9),
                        )
                      else
                        const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: SpendlyLogo(size: 26),
                        ),
                      Expanded(
                        child: Text(
                          _currentScreenTitle(),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: g.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        settings.reportingCurrency,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: g.tealAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Main Content Area
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: _buildActiveScreen(),
                ),
              ),

              // Floating 5-Tab Liquid Glass Pill Bottom Dock
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: GlassSurface(
                  tier: GlassTier.shell,
                  lowGpuSolidMode: settings.lowGpuSolidMode,
                  borderRadius: 22,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Row(
                    children: [
                      _mobileDockItem(
                          Icons.home_outlined, s.navHome, _selectedDest == 0,
                          () => _navigateTo(0)),
                      _mobileDockItem(Icons.swap_horiz_rounded, s.navLedger,
                          _selectedDest == 1, () => _navigateTo(1)),
                      // Center Elevated + Add Transaction Button
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => showAddTransactionModal(context),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: g.ctaPrimaryBg,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.add_rounded,
                                    size: 20, color: Colors.white),
                                Text(
                                  s.navAdd,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      _mobileDockItem(Icons.pie_chart_outline_rounded,
                          s.navBudgets, _selectedDest == 4, () => _navigateTo(4)),
                      _mobileDockItem(
                        Icons.grid_view_rounded,
                        s.navMore,
                        _selectedDest == 9 || isSubPageInMore,
                        () => _navigateTo(9),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mobileDockItem(
    IconData icon,
    String label,
    bool selected,
    VoidCallback onTap,
  ) {
    final g = context.glass;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? g.incomeColor : g.textSecondary,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? g.incomeColor : g.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Android "More" Hub giving one-tap access to Accounts, Categories,
  /// Savings Goals, Financial Overview, Data Management, and Settings.
  Widget _buildMobileMoreHub(BuildContext context) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = ref.watch(appSettingsProvider);

    final items = [
      (2, Icons.account_balance_wallet_outlined, s.navAccounts,
          'Cash, Bank, bKash, Nagad & Multi-Currency'),
      (3, Icons.category_outlined, s.navCategories,
          'Income & Expense Categories and Subcategories'),
      (5, Icons.savings_outlined, s.navSavingsGoals,
          'Track savings targets & contributions'),
      (6, Icons.insights_rounded, s.navOverview,
          'Monthly, Yearly & Analytics Reports'),
      (7, Icons.import_export_rounded, s.navDataManagement,
          'Local Backup & Restore, PDF Reports, CSV & XLSX'),
      (8, Icons.settings_outlined, s.navSettings,
          'Themes, Low-GPU Mode, Language & FX Rates'),
    ];

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final item = items[i];
        return InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _navigateTo(item.$1),
          child: GlassSurface(
            lowGpuSolidMode: settings.lowGpuSolidMode,
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: g.tealAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(item.$2, color: g.tealAccent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.$3,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: g.textPrimary,
                        ),
                      ),
                      Text(
                        item.$4,
                        style: TextStyle(fontSize: 11.5, color: g.textMuted),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: g.textSecondary),
              ],
            ),
          ),
        );
      },
    );
  }
}
