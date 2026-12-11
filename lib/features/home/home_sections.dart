/// Groups Home's upcoming items under time headings such as "Up next" and
/// "Next month". Each heading covers the days after the one before it, so a
/// date-sorted list stays in order and every item lands in exactly one group.
library;

String homeSectionFor(DateTime due, DateTime today) {
  final start = DateTime(today.year, today.month, today.day);
  final day = DateTime(due.year, due.month, due.day);
  final days = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
  if (days < 0) return 'Overdue';
  if (days <= 7) return 'Up next';
  if (days <= 14) return 'Next week';
  if (day.year == start.year && day.month == start.month) {
    return 'Later this month';
  }
  final nextMonth = DateTime(start.year, start.month + 1);
  if (day.year == nextMonth.year && day.month == nextMonth.month) {
    return 'Next month';
  }
  if (day.year == start.year) return 'Later this year';
  if (day.year == start.year + 1) return 'Next year';
  return 'Further ahead';
}
