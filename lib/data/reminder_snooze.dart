import 'occasion_calendar.dart';

/// A record's local field saying when to remind again after "Tomorrow",
/// "Next week" and the like on a phone reminder. It isn't shared with a
/// household, so it only puts off this phone's reminder.
const remindAgainField = 'remindAgainAt';

/// A local field with the date of the birthday or occasion you said was all
/// sorted, so its remaining reminders that time stop.
const remindersSortedForField = 'remindersSortedFor';

/// Stored with the date the reminder is about, so a snooze is forgotten once
/// that date changes, such as when a task repeats or a renewal is recorded.
String remindAgainValue(DateTime at, DateTime due) =>
    '${at.toIso8601String()}@${dateValue(due)}';

/// When to remind again about the date [due], if you put it off.
DateTime? remindAgainAt(Map<String, String> fields, DateTime due) {
  final parts = (fields[remindAgainField] ?? '').split('@');
  if (parts.length != 2 || parts.last != dateValue(due)) return null;
  return DateTime.tryParse(parts.first);
}

/// Whether you said the plan for the date [due] is all sorted.
bool remindersSorted(Map<String, String> fields, DateTime due) =>
    fields[remindersSortedForField] == dateValue(due);
