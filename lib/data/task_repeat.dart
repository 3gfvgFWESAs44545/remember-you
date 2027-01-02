import 'occasion_calendar.dart';
import 'app_database.dart';
import 'extra_tools.dart';
import 'list_sort.dart';
import 'reminder_snooze.dart';
import 'repeat_rule.dart';

export 'repeat_rule.dart';

enum TaskDoneStyle { keep, hideAfterDay, section }

/// The Task list's own settings, kept on this device.
typedef TaskPreferences = ({
  bool allowRepeats,
  bool repeatFromDone,
  TaskDoneStyle done,
  bool assignToMe,
});

const tasksAllowRepeatsKey = 'tasksAllowRepeats';
const tasksRepeatFromKey = 'tasksRepeatFrom';
const tasksDoneKey = 'tasksDone';
const tasksAssignKey = 'tasksDefaultAssignee';

Future<TaskPreferences> loadTaskPreferences(AppDatabase database) async {
  final done = await database.readSetting(tasksDoneKey);
  return (
    allowRepeats: await database.readSetting(tasksAllowRepeatsKey) != 'no',
    repeatFromDone: await database.readSetting(tasksRepeatFromKey) == 'done',
    done:
        TaskDoneStyle.values.where((style) => style.name == done).firstOrNull ??
        TaskDoneStyle.section,
    assignToMe: await database.readSetting(tasksAssignKey) == 'me',
  );
}

/// Ticks a task off. A repeating task leaves a completed copy in history and
/// comes back with its next due date.
Future<void> completeTask(
  AppDatabase database,
  HouseholdRecord task, {
  required bool repeatFromDone,
  DateTime? now,
}) => database.transaction(() async {
  final today = dateOnly(now ?? DateTime.now());
  // A snoozed reminder is done with too.
  final fields = {...task.fields}..remove(remindAgainField);
  final repeat = TaskRepeat.parse(fields['repeat']);
  final turnId = repeat == null ? null : await database.nextTurnId(task.id);
  await database.saveRecord(
    RecordKind.tasks,
    {...fields, 'complete': 'yes', 'completedAt': dateValue(today)},
    id: task.id,
    expected: task.fields,
  );
  if (repeat == null) return;
  final next = _comesBackOn(
    repeat,
    DateTime.tryParse(fields['date'] ?? ''),
    today,
    fromDone: repeat.fromDone ?? repeatFromDone,
  );
  final comesBackAs = await database.addRecord(RecordKind.tasks, {
    ...fields,
    'date': dateValue(next),
    'complete': 'no',
    'completedAt': '',
  });
  if (turnId != null) await database.shareAsTurn(comesBackAs, turnId);
  await database.takeListPlace(AppList.tasks, '${task.id}', '$comesBackAs');
});

/// When a task ticked off on [ticked] comes back. It's counted from [due] to
/// keep to its schedule, or from the day it was ticked with [fromDone].
///
/// Ticking one off late doesn't use up the next: January's car check done in
/// February still leaves February's to do. When more than one has gone by,
/// only the latest comes back, so they don't pile up.
DateTime _comesBackOn(
  TaskRepeat repeat,
  DateTime? due,
  DateTime ticked, {
  required bool fromDone,
}) {
  if (due == null) return repeat.next(ticked);
  if (fromDone) return repeat.nextAfterDone(due, ticked);
  var next = repeat.next(due);
  while (true) {
    final after = repeat.next(next);
    if (after.isAfter(ticked)) return next;
    next = after;
  }
}

/// The next one that ticking off [task] added, if it's still waiting and
/// hasn't been changed since.
///
/// It's found by what it says, not by a saved link, so it works for tasks
/// ticked off on another phone in the household too.
Future<HouseholdRecord?> _nextAddedBy(
  AppDatabase database,
  HouseholdRecord task,
) async {
  final fields = task.fields;
  final repeat = TaskRepeat.parse(fields['repeat']);
  final ticked = DateTime.tryParse(fields['completedAt'] ?? '');
  if (repeat == null || ticked == null) return null;
  // The setting may have changed since, or differ on the phone it was
  // ticked on, so either way of counting will do.
  final dates = {
    for (final fromDone in [true, false])
      dateValue(
        _comesBackOn(
          repeat,
          DateTime.tryParse(fields['date'] ?? ''),
          ticked,
          fromDone: fromDone,
        ),
      ),
  };
  const same = ['title', 'notes', 'repeat', 'assignedTo', 'person', 'occasion'];
  return (await database.loadRecords(RecordKind.tasks))
      .where(
        (other) =>
            other.id != task.id &&
            other.fields['complete'] != 'yes' &&
            dates.contains(other.fields['date']) &&
            same.every(
              (field) => (other.fields[field] ?? '') == (fields[field] ?? ''),
            ),
      )
      .lastOrNull;
}

/// Ticks a task off, or puts it back on the list. Putting a repeating task
/// back takes away the next one that ticking it off added.
Future<void> setTaskDone(
  AppDatabase database,
  HouseholdRecord task,
  bool done,
) async {
  if (done) {
    await completeTask(
      database,
      task,
      repeatFromDone: (await loadTaskPreferences(database)).repeatFromDone,
    );
    return;
  }
  await database.transaction(() async {
    final next = await _nextAddedBy(database, task);
    await database.saveRecord(
      RecordKind.tasks,
      {...task.fields, 'complete': 'no', 'completedAt': ''},
      id: task.id,
      expected: task.fields,
    );
    if (next == null) return;
    await database.takeListPlace(AppList.tasks, '${next.id}', '${task.id}');
    await database.deleteRecord(
      RecordKind.tasks,
      next.id,
      expected: next.fields,
    );
  });
}

DateTime dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);
