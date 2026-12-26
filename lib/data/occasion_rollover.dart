/// What happens to occasions once their day has passed, so nobody has to
/// mark them complete and nothing on Home is left "overdue".
///
/// A repeating occasion, such as Christmas, moves on to its next date with
/// its checklist unticked. The year that's gone, ticked off or not, is kept
/// for History. A one-off occasion is marked complete. Milestones move on
/// too, by the rules in milestones.dart.
library;

import 'app_database.dart';
import 'milestones.dart';
import 'occasion_calendar.dart';
import 'occasion_plans.dart';

/// The fields to save once [fields], an occasion that isn't a milestone, has
/// passed by [today], or null when there's nothing to change. [hasGifts] says
/// whether it had gifts, so a year without any plans isn't kept for History.
Map<String, String>? movedOnOccasion(
  Map<String, String> fields,
  DateTime today, {
  bool hasGifts = false,
}) {
  final due = DateTime.tryParse(fields['date'] ?? '');
  if (due == null || !due.isBefore(today) || fields['complete'] == 'yes') {
    return null;
  }
  final recurrence = fields['recurrence'] ?? 'Yearly';
  // Custom dates have no rule to work out the next one from.
  if (recurrence == 'One-off' || recurrence == 'Custom') {
    return {...fields, 'complete': 'yes'};
  }
  var periods = 1;
  var next = advanceDate(due, recurrence);
  while (next.isBefore(today)) {
    next = advanceDate(due, recurrence, periods: ++periods);
  }
  final occurrence = occasionOccurrence(fields);
  final tasks = readOccasionTasks(fields['tasks']);
  return {
    ...fields,
    'date': dateValue(next),
    // Counts every date gone by, so phones in a household that open the app
    // in different years still agree which one this is.
    'occasionOccurrence': '${occurrence + periods}',
    if (tasks.isNotEmpty || hasGifts)
      'planHistory': writePlanHistory(readPlanHistory(fields['planHistory']), (
        order: occurrence,
        date: dateValue(due),
        tasks: tasks,
      )),
    if (tasks.isNotEmpty)
      'tasks': writeOccasionTasks(
        tasks.map((task) => (title: task.title, done: false)),
      ),
  };
}

/// Moves on every occasion and milestone whose day has passed. Returns how
/// many changed. Runs whenever Home, Occasions, a person's page or the
/// reminders load.
Future<int> moveOccasionsOn(AppDatabase database, {DateTime? now}) async {
  final clock = now ?? DateTime.now();
  final today = DateTime(clock.year, clock.month, clock.day);
  final occasions = await database.loadRecords(RecordKind.occasions);
  if (occasions.isEmpty) return 0;
  final names = {
    for (final person in await database.loadRecords(RecordKind.people))
      person.id: (person.fields['title'] ?? '').trim(),
  };
  final gifts = await database.loadRecords(RecordKind.gifts);
  var moved = 0;
  for (final record in occasions) {
    final updated = isMilestone(record.fields)
        ? movedOnMilestone(record.fields, today, names: names)
        : movedOnOccasion(
            record.fields,
            today,
            hasGifts: gifts.any((gift) => isCurrentOccasionGift(gift, record)),
          );
    if (updated == null) continue;
    try {
      await database.saveRecord(
        RecordKind.occasions,
        updated,
        id: record.id,
        expected: record.fields,
      );
      moved++;
    } on StaleRecordException {
      // Someone changed it meanwhile; it moves on next time.
    }
  }
  return moved;
}
