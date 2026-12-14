import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/spendly_theme.dart';
import '../../../domain/models/models.dart';
import '../../../providers/spendly_providers.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/money_text.dart';

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final data = ref.watch(spendlyDataProvider).value;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final settings = data.settings;

    final incCats =
        data.categories.where((c) => c.kind == CategoryKind.income).toList();
    final expCats =
        data.categories.where((c) => c.kind == CategoryKind.expense).toList();
    final isWide = MediaQuery.sizeOf(context).width >= 820;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        GlassSurface(
          lowGpuSolidMode: settings.lowGpuSolidMode,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${s.navCategories} (${data.categories.length})',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: g.textPrimary,
                ),
              ),
              FilledButton.icon(
                onPressed: () => _showCreateCategoryDialog(context, ref),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(s.addCategory),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _categorySection(
                    context, ref, data, '${s.income} (${incCats.length})', incCats, g.incomeColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _categorySection(
                    context, ref, data, '${s.expense} (${expCats.length})', expCats, g.expenseColor),
              ),
            ],
          )
        else ...[
          _categorySection(
              context, ref, data, '${s.expense} (${expCats.length})', expCats, g.expenseColor),
          const SizedBox(height: 12),
          _categorySection(
              context, ref, data, '${s.income} (${incCats.length})', incCats, g.incomeColor),
        ],
      ],
    );
  }

  Widget _categorySection(
    BuildContext context,
    WidgetRef ref,
    SpendlyAppData data,
    String title,
    List<Category> cats,
    Color accent,
  ) {
    final g = context.glass;
    final s = ref.watch(appStringsProvider);
    final settings = data.settings;

    return GlassSurface(
      lowGpuSolidMode: settings.lowGpuSolidMode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
          const SizedBox(height: 10),
          for (final c in cats) ...[
            Builder(
              builder: (_) {
                final subs = data.subcategories
                    .where((sub) => sub.categoryId == c.id)
                    .toList();
                final col = SpendlyIcons.parseHex(c.colorHex);
                return DataWell(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: col.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              SpendlyIcons.fromKey(c.iconKey),
                              size: 17,
                              color: col,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.localizedName(settings.languageCode),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: c.isArchived
                                        ? g.textMuted
                                        : g.textPrimary,
                                  ),
                                ),
                                Text(
                                  settings.languageCode == 'bn'
                                      ? c.nameEn
                                      : c.nameBn,
                                  style: TextStyle(
                                      fontSize: 11, color: g.textMuted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: s.addSubcategory,
                            icon: Icon(Icons.playlist_add_rounded,
                                size: 18, color: g.tealAccent),
                            onPressed: () =>
                                _showAddSubcategoryDialog(context, ref, c),
                          ),
                          IconButton(
                            tooltip: c.isArchived ? s.unarchive : s.archive,
                            icon: Icon(
                              c.isArchived
                                  ? Icons.unarchive_outlined
                                  : Icons.archive_outlined,
                              size: 18,
                              color: g.textSecondary,
                            ),
                            onPressed: () async {
                              await ref
                                  .read(repositoryProvider)
                                  .setCategoryArchived(c.id, !c.isArchived);
                              await ref
                                  .read(spendlyDataProvider.notifier)
                                  .refresh();
                            },
                          ),
                        ],
                      ),
                      if (subs.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final sub in subs)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  sub.localizedName(settings.languageCode),
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Future<void> _showCreateCategoryDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final s = ref.read(appStringsProvider);
    final enCtrl = TextEditingController();
    final bnCtrl = TextEditingController();
    var kind = CategoryKind.expense;
    var colorHex = '#10B981';
    var iconKey = 'category';

    final icons = [
      'home', 'shopping_cart', 'restaurant', 'directions_car',
      'bolt', 'local_hospital', 'school', 'work', 'laptop', 'savings',
    ];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: Text(s.addCategory),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: enCtrl,
                  decoration: const InputDecoration(labelText: 'Name (English)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bnCtrl,
                  decoration: const InputDecoration(labelText: 'নাম (বাংলা)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<CategoryKind>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'Kind'),
                  items: [
                    DropdownMenuItem(value: CategoryKind.expense, child: Text(s.expense)),
                    DropdownMenuItem(value: CategoryKind.income, child: Text(s.income)),
                  ],
                  onChanged: (v) => setSt(() => kind = v!),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final k in icons)
                      ChoiceChip(
                        selected: iconKey == k,
                        label: Icon(SpendlyIcons.fromKey(k), size: 18),
                        onSelected: (_) => setSt(() => iconKey = k),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
            FilledButton(
              onPressed: () async {
                if (enCtrl.text.trim().isEmpty) return;
                await ref.read(repositoryProvider).createCategory(
                      nameEn: enCtrl.text.trim(),
                      nameBn: bnCtrl.text.trim(),
                      kind: kind,
                      colorHex: colorHex,
                      iconKey: iconKey,
                    );
                await ref.read(spendlyDataProvider.notifier).refresh();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddSubcategoryDialog(
    BuildContext context,
    WidgetRef ref,
    Category parent,
  ) async {
    final s = ref.read(appStringsProvider);
    final enCtrl = TextEditingController();
    final bnCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${s.addSubcategory} (${parent.nameEn})'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: enCtrl,
              decoration: const InputDecoration(labelText: 'Subcategory (English)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: bnCtrl,
              decoration: const InputDecoration(labelText: 'সাব-ক্যাটাগরি (বাংলা)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          FilledButton(
            onPressed: () async {
              if (enCtrl.text.trim().isEmpty) return;
              await ref.read(repositoryProvider).createSubcategory(
                    categoryId: parent.id,
                    nameEn: enCtrl.text.trim(),
                    nameBn: bnCtrl.text.trim(),
                  );
              await ref.read(spendlyDataProvider.notifier).refresh();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
  }
}
