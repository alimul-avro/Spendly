/// Pure date and reporting period utilities for Spendly.
class DatePeriod {
  final DateTime start; // inclusive (00:00:00.000)
  final DateTime endExclusive; // exclusive next-day midnight

  const DatePeriod({
    required this.start,
    required this.endExclusive,
  });

  factory DatePeriod.forDay(DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    return DatePeriod(
      start: start,
      endExclusive: start.add(const Duration(days: 1)),
    );
  }

  /// 7-day week containing [anchor] starting on [firstDayOfWeek]
  /// (`DateTime.monday` = 1 .. `DateTime.sunday` = 7).
  factory DatePeriod.forWeek(
    DateTime anchor, {
    int firstDayOfWeek = DateTime.monday,
  }) {
    final dayStart = DateTime(anchor.year, anchor.month, anchor.day);
    final diff = (dayStart.weekday - firstDayOfWeek + 7) % 7;
    final start = dayStart.subtract(Duration(days: diff));
    return DatePeriod(
      start: start,
      endExclusive: start.add(const Duration(days: 7)),
    );
  }

  factory DatePeriod.forMonth(int year, int month) {
    final start = DateTime(year, month, 1);
    final endExclusive = month == 12
        ? DateTime(year + 1, 1, 1)
        : DateTime(year, month + 1, 1);
    return DatePeriod(start: start, endExclusive: endExclusive);
  }

  factory DatePeriod.forYear(int year) {
    return DatePeriod(
      start: DateTime(year, 1, 1),
      endExclusive: DateTime(year + 1, 1, 1),
    );
  }

  factory DatePeriod.forCustomRange(DateTime startDate, DateTime endInclusive) {
    final s = DateTime(startDate.year, startDate.month, startDate.day);
    final e = DateTime(endInclusive.year, endInclusive.month, endInclusive.day);
    if (e.isBefore(s)) {
      throw ArgumentError('End date cannot be earlier than start date.');
    }
    return DatePeriod(
      start: s,
      endExclusive: e.add(const Duration(days: 1)),
    );
  }

  DateTime get endInclusive =>
      endExclusive.subtract(const Duration(days: 1));

  bool contains(DateTime dt) {
    return !dt.isBefore(start) && dt.isBefore(endExclusive);
  }

  int get dayCount => endExclusive.difference(start).inDays;

  DatePeriod previousMonth() {
    final prevYear = start.month == 1 ? start.year - 1 : start.year;
    final prevMonth = start.month == 1 ? 12 : start.month - 1;
    return DatePeriod.forMonth(prevYear, prevMonth);
  }

  DatePeriod nextMonth() {
    final nextYear = start.month == 12 ? start.year + 1 : start.year;
    final nextMonth = start.month == 12 ? 1 : start.month + 1;
    return DatePeriod.forMonth(nextYear, nextMonth);
  }

  DatePeriod previousWeek() {
    return DatePeriod(
      start: start.subtract(const Duration(days: 7)),
      endExclusive: start,
    );
  }
}
