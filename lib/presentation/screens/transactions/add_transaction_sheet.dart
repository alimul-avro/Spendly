import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/currency.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/theme/spendly_theme.dart';
import '../../../domain/models/models.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';

/// Unified Add / Edit Transaction Modal (Windows Dialog / Android Bottom Sheet).
/// Supports Expense, Income, Transfer (same & cross-currency with fee), and Refund.
Future<void> showAddTransactionModal(
  BuildContext context, {
  MoneyTransaction? existing,
  TransactionType initialType = TransactionType.expense,
}) async {
  final isWide = MediaQuery.sizeOf(context).width >= 760;
  if (isWide) {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: _AddTransactionForm(
            existing: existing,
            initialType: initialType,
            isBottomSheet: false,
          ),
        ),
      ),
    );
  } else {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: _AddTransactionForm(
          existing: existing,
          initialType: initialType,
          isBottomSheet: true,
        ),
      ),
    );
  }
}

class _AddTransactionForm extends ConsumerStatefulWidget {
  final MoneyTransaction? existing;
  final TransactionType initialType;
  final bool isBottomSheet;

  const _AddTransactionForm({
    this.existing,
    required this.initialType,
    required this.isBottomSheet,
  });

  @override
  ConsumerState<_AddTransactionForm> createState() =>
      _AddTransactionFormState();
}

class _AddTransactionFormState extends ConsumerState<_AddTransactionForm> {
  late TransactionType _type;
  late DateTime _occurredAt;
  String? _accountId;
  String? _toAccountId;
  String? _categoryId;
  String? _subcategoryId;

  final _amountCtrl = TextEditingController();
  final _destAmountCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();
  final _feeCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    if (ex != null) {
      _type = ex.type.isTransfer ? TransactionType.transferOut : ex.type;
      _occurredAt = ex.occurredAt;
      _accountId = ex.accountId;
      _toAccountId = ex.counterAccountId;
      _categoryId = ex.categoryId;
      _subcategoryId = ex.subcategoryId;
      _amountCtrl.text =
          '${ex.amountMinor ~/ 100}.${(ex.amountMinor % 100).toString().padLeft(2, '0')}';
      _descCtrl.text = ex.description;
      _notesCtrl.text = ex.notes;
      if (ex.feeMinor > 0) {
        _feeCtrl.text =
            '${ex.feeMinor ~/ 100}.${(ex.feeMinor % 100).toString().padLeft(2, '0')}';
      }
    } else {
      _type = widget.initialType;
      _occurredAt = DateTime.now();
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _destAmountCtrl.dispose();
    _rateCtrl.dispose();
    _feeCtrl.dispose();
    _descCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  bool get _isTransfer => _type == TransactionType.transferOut;

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    final settings = ref.watch(appSettingsProvider);

    if (data == null) return const SizedBox.shrink();

    final activeAccounts = data.accounts.where((a) => !a.isArchived).toList();
    if (_accountId == null && activeAccounts.isNotEmpty) {
      _accountId = activeAccounts.first.id;
    }
    if (_toAccountId == null && activeAccounts.length > 1) {
      _toAccountId = activeAccounts
          .firstWhere((a) => a.id != _accountId, orElse: () => activeAccounts.first)
          .id;
    }

    final fromAcc = _accountId != null ? data.accountById(_accountId!) : null;
    final toAcc = _toAccountId != null ? data.accountById(_toAccountId!) : null;
    final isCrossCurrency = _isTransfer &&
        fromAcc != null &&
        toAcc != null &&
        fromAcc.currency.toUpperCase() != toAcc.currency.toUpperCase();

    final targetCatKind = _type == TransactionType.income
        ? CategoryKind.income
        : CategoryKind.expense;
    final filteredCats = data.categories
        .where((c) => !c.isArchived && c.kind == targetCatKind)
        .toList();
    if (!_isTransfer &&
        (_categoryId == null ||
            !filteredCats.any((c) => c.id == _categoryId)) &&
        filteredCats.isNotEmpty) {
      _categoryId = filteredCats.first.id;
    }

    final filteredSubs = data.subcategories
        .where((sub) => !sub.isArchived && sub.categoryId == _categoryId)
        .toList();

    final content = SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.isBottomSheet)
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: g.textMuted.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.existing == null ? s.addTransaction : s.editTransaction,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: g.textPrimary,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, color: g.textSecondary),
                tooltip: s.cancel,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (activeAccounts.isEmpty)
            DataWell(
              child: Text(
                s.isBn
                    ? 'লেনদেন যোগ করার আগে অনুগ্রহ করে Accounts থেকে কমপক্ষে একটি অ্যাকাউন্ট তৈরি করুন।'
                    : 'Please create at least one account in Accounts before logging a transaction.',
                style: TextStyle(color: g.warningColor, fontWeight: FontWeight.w600),
              ),
            )
          else ...[
            // Transaction Type Selector (disabled on edit for transfers to preserve pair integrity)
            if (widget.existing == null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _typeChip(TransactionType.expense, s.expense, g.expenseColor),
                  _typeChip(TransactionType.income, s.income, g.incomeColor),
                  _typeChip(TransactionType.transferOut, s.transfer, g.tealAccent),
                  _typeChip(TransactionType.refund, s.refund, g.warningColor),
                ],
              ),
            const SizedBox(height: 12),

            // Amount Input (supports inline math like "1200 + 450")
            TextField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: g.textPrimary,
                fontFamily: 'JetBrainsMono',
              ),
              decoration: InputDecoration(
                labelText:
                    '${s.amount} (${fromAcc?.currency ?? settings.reportingCurrency})',
                prefixText:
                    '${SupportedCurrencies.byCode(fromAcc?.currency ?? 'BDT').symbol} ',
                hintText: '0.00 (supports 1200 + 450)',
              ),
            ),
            const SizedBox(height: 12),

            // Account Selection
            DropdownButtonFormField<String>(
              initialValue: _accountId,
              decoration: InputDecoration(
                labelText: _isTransfer ? s.fromAccount : s.account,
              ),
              items: activeAccounts
                  .map(
                    (a) => DropdownMenuItem(
                      value: a.id,
                      child: Text('${a.name} (${a.currency})'),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _accountId = v),
            ),

            if (_isTransfer) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _toAccountId,
                decoration: InputDecoration(labelText: s.toAccount),
                items: activeAccounts
                    .map(
                      (a) => DropdownMenuItem(
                        value: a.id,
                        child: Text('${a.name} (${a.currency})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _toAccountId = v),
              ),
              if (isCrossCurrency) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _destAmountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Dest. Amount (${toAcc.currency})',
                          hintText: 'Exact received',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _rateCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: s.exchangeRate,
                          hintText: 'e.g. 120.50',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _feeCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: '${s.transferFee} (${fromAcc?.currency ?? 'BDT'})',
                  hintText: '0.00',
                ),
              ),
            ] else ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _categoryId,
                decoration: InputDecoration(labelText: s.category),
                items: filteredCats
                    .map(
                      (c) => DropdownMenuItem(
                        value: c.id,
                        child: Text(c.localizedName(settings.languageCode)),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() {
                  _categoryId = v;
                  _subcategoryId = null;
                }),
              ),
              if (filteredSubs.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _subcategoryId,
                  decoration: InputDecoration(labelText: s.subcategory),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('—'),
                    ),
                    ...filteredSubs.map(
                      (sub) => DropdownMenuItem<String?>(
                        value: sub.id,
                        child: Text(sub.localizedName(settings.languageCode)),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _subcategoryId = v),
                ),
              ],
            ],

            const SizedBox(height: 12),
            // Date Picker Row
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _occurredAt,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (picked != null) {
                  setState(() {
                    _occurredAt = DateTime(
                      picked.year,
                      picked.month,
                      picked.day,
                      _occurredAt.hour,
                      _occurredAt.minute,
                    );
                  });
                }
              },
              child: DataWell(
                child: Row(
                  children: [
                    Icon(Icons.calendar_today_rounded,
                        size: 18, color: g.tealAccent),
                    const SizedBox(width: 10),
                    Text(
                      '${s.date}: ${_occurredAt.year}-${_occurredAt.month.toString().padLeft(2, '0')}-${_occurredAt.day.toString().padLeft(2, '0')}',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: g.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              decoration: InputDecoration(
                labelText: s.description,
                hintText: _isTransfer
                    ? 'e.g. Bank to bKash Topup'
                    : 'e.g. Shwapno Groceries / Monthly Salary',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: InputDecoration(labelText: s.notes),
            ),

            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(
                  color: g.expenseColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  child: Text(s.cancel),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _saving ? null : () => _submit(isCrossCurrency),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(s.save),
                ),
              ],
            ),
          ],
        ],
      ),
    );

    return GlassSurface(
      tier: GlassTier.modal,
      lowGpuSolidMode: settings.lowGpuSolidMode,
      borderRadius: widget.isBottomSheet ? 26 : 20,
      padding: const EdgeInsets.all(20),
      child: content,
    );
  }

  Widget _typeChip(TransactionType type, String label, Color accent) {
    final selected = _type == type;
    final g = context.glass;
    return ChoiceChip(
      selected: selected,
      label: Text(label),
      selectedColor: accent.withValues(alpha: 0.22),
      labelStyle: TextStyle(
        fontWeight: FontWeight.w700,
        color: selected ? accent : g.textSecondary,
      ),
      side: BorderSide(color: selected ? accent : g.dataWellBorder),
      onSelected: (_) => setState(() {
        _type = type;
        _error = null;
      }),
    );
  }

  Future<void> _submit(bool isCrossCurrency) async {
    final amountMinor = MoneyFormatter.parseToMinorUnits(_amountCtrl.text);
    if (amountMinor == null || amountMinor <= 0) {
      setState(() => _error = 'Please enter a valid amount greater than zero.');
      return;
    }
    if (_accountId == null) {
      setState(() => _error = 'Please select an account.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final repo = ref.read(repositoryProvider);
      if (widget.existing != null) {
        await repo.updateTransaction(
          widget.existing!.copyWith(
            amountMinor: amountMinor,
            accountId: _accountId,
            categoryId: _isTransfer ? null : _categoryId,
            subcategoryId: _isTransfer ? null : _subcategoryId,
            occurredAt: _occurredAt,
            description: _descCtrl.text.trim(),
            notes: _notesCtrl.text.trim(),
          ),
        );
      } else if (_isTransfer) {
        if (_toAccountId == null || _toAccountId == _accountId) {
          setState(() {
            _saving = false;
            _error = 'Select a different destination account for a transfer.';
          });
          return;
        }
        final feeMinor = _feeCtrl.text.trim().isEmpty
            ? 0
            : (MoneyFormatter.parseToMinorUnits(_feeCtrl.text) ?? -1);
        if (feeMinor < 0) {
          setState(() {
            _saving = false;
            _error = 'Transfer fee must be a valid non-negative amount.';
          });
          return;
        }
        int? destMinor;
        int? rateMicros;
        if (isCrossCurrency) {
          if (_destAmountCtrl.text.trim().isNotEmpty) {
            destMinor = MoneyFormatter.parseToMinorUnits(_destAmountCtrl.text);
          }
          if (_rateCtrl.text.trim().isNotEmpty) {
            rateMicros = MoneyMath.parseRateToMicros(_rateCtrl.text);
          }
          if ((destMinor == null || destMinor <= 0) &&
              (rateMicros == null || rateMicros <= 0)) {
            setState(() {
              _saving = false;
              _error =
                  'Cross-currency transfer requires destination amount or exchange rate.';
            });
            return;
          }
        }
        await repo.addTransfer(
          fromAccountId: _accountId!,
          toAccountId: _toAccountId!,
          sourceAmountMinor: amountMinor,
          destinationAmountMinor: destMinor,
          exchangeRateMicros: rateMicros,
          feeMinor: feeMinor,
          occurredAt: _occurredAt,
          description: _descCtrl.text.trim(),
          notes: _notesCtrl.text.trim(),
        );
      } else {
        await repo.addStandardTransaction(
          type: _type,
          amountMinor: amountMinor,
          accountId: _accountId!,
          categoryId: _categoryId,
          subcategoryId: _subcategoryId,
          occurredAt: _occurredAt,
          description: _descCtrl.text.trim().isEmpty
              ? _type.dbValue.toUpperCase()
              : _descCtrl.text.trim(),
          notes: _notesCtrl.text.trim(),
        );
      }

      await ref.read(spendlyDataProvider.notifier).refresh();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }
}
