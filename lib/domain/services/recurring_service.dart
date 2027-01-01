import 'package:uuid/uuid.dart';

import '../../data/repositories/spendly_repository.dart';

/// Executes due recurring transaction rules idempotently and updates nextRunAt.
class RecurringService {
  final SpendlyRepository repository;

  const RecurringService(this.repository);

  /// The same on all devices of one person, so that two devices that are synced never
  /// book the same occurrence twice.
  static String occurrenceId(String ruleId, DateTime at) => const Uuid().v5(
    Namespace.url.value,
    'spendly:recurring:$ruleId:${at.millisecondsSinceEpoch}',
  );

  /// Generates all due transactions up to [asOf] and returns the number created.
  Future<int> processDueRules({DateTime? asOf}) async {
    final now = asOf ?? DateTime.now();
    final rules = await repository.getRecurringRules();
    final db = await repository.appDatabase.database;
    var createdCount = 0;

    for (final rule in rules) {
      if (!rule.isActive) continue;
      var cursor = rule.nextRunAt;
      DateTime? lastExecuted = rule.lastRunAt;
      var guard = 0;

      while (!cursor.isAfter(now) && guard < 120) {
        if (rule.endAt != null && cursor.isAfter(rule.endAt!)) {
          await repository.updateRecurringRuleStatus(rule.id, false);
          break;
        }
        final id = occurrenceId(rule.id, cursor);
        final known = await db.query(
          'transactions',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [id],
        );
        if (known.isEmpty) {
          await repository.addStandardTransaction(
            id: id,
            type: rule.type,
            amountMinor: rule.amountMinor,
            accountId: rule.accountId,
            categoryId: rule.categoryId,
            subcategoryId: rule.subcategoryId,
            occurredAt: cursor,
            description: rule.title,
            notes: rule.notes,
            recurringRuleId: rule.id,
          );
          createdCount++;
        }
        lastExecuted = cursor;
        cursor = rule.computeNextOccurrence(cursor);
        guard++;
      }

      if (lastExecuted != rule.lastRunAt) {
        final stillActive =
            rule.endAt == null || !cursor.isAfter(rule.endAt!);
        await db.update(
          'recurring_rules',
          {
            'next_run_at': cursor.millisecondsSinceEpoch,
            'last_run_at': lastExecuted!.millisecondsSinceEpoch,
            'is_active': stillActive ? 1 : 0,
          },
          where: 'id = ?',
          whereArgs: [rule.id],
        );
      }
    }

    return createdCount;
  }
}
