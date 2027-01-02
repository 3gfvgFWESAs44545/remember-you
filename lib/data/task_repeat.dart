import 'occasion_calendar.dart';
import 'app_database.dart';
import 'extra_tools.dart';
import 'list_sort.dart';
import 'reminder_snooze.dart';

/// How a task comes back once it is ticked off.
///
/// Stored in a task's `repeat` field as `daily`, `weekly:1,4` (ISO weekdays,
/// Monday is 1), `monthly`, `yearly` or `every:3` (days). Empty means once.
sealed class TaskRepeat {
  const TaskRepeat();

  static TaskRepeat? parse(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    if (text == 'daily') return const EveryDays(1);
    if (text == 'monthly') return const Monthly();
    if (text == 'yearly') return const Yearly();
    if (text.startsWith('every:')) {
      final days = int.tryParse(text.substring(6));
      return days == null || days < 1 || days > 365 ? null : EveryDays(days);
    }
    if (text == 'weekly') return const Weekly({});
    if (text.startsWith('weekly:')) {
      final days = {
        for (final part in text.substring(7).split(','))
          if (int.tryParse(part) case final day? when day >= 1 && day <= 7) day,
      };
      return Weekly(days);
    }
    return null;
  }

  String get value;
  String get label;

  /// The next due date after [from].
  DateTime next(DateTime from);
}

class EveryDays extends TaskRepeat {
  const EveryDays(this.days);
  final int days;

  @override
  String get value => days == 1 ? 'daily' : 'every:$days';

  @override
  String get label => days == 1 ? 'Daily' : 'Every $days days';

  @override
  DateTime next(DateTime from) =>
      DateTime(from.year, from.month, from.day + days);
}

class Weekly extends TaskRepeat {
  const Weekly(this.weekdays);

  /// ISO weekdays. Empty means the same weekday as the due date.
  final Set<int> weekdays;

  static const names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  String get value => weekdays.isEmpty
      ? 'weekly'
      : 'weekly:${(weekdays.toList()..sort()).join(',')}';

  @override
  String get label {
    if (weekdays.isEmpty) return 'Weekly';
    final sorted = weekdays.toList()..sort();
    if (sorted.length == 1) return 'Every ${names[sorted.single - 1]}';
    return 'Every ${sorted.map((day) => names[day - 1].substring(0, 3)).join(', ')}';
  }

  @override
  DateTime next(DateTime from) {
    if (weekdays.isEmpty) {
      return DateTime(from.year, from.month, from.day + 7);
    }
    for (var offset = 1; offset <= 7; offset++) {
      final candidate = DateTime(from.year, from.month, from.day + offset);
      if (weekdays.contains(candidate.weekday)) return candidate;
    }
    return DateTime(from.year, from.month, from.day + 7);
  }
}

class Monthly extends TaskRepeat {
  const Monthly();

  @override
  String get value => 'monthly';

  @override
  String get label => 'Monthly';

  @override
  DateTime next(DateTime from) {
    final lastDay = DateTime(from.year, from.month + 2, 0).day;
    return DateTime(
      from.year,
      from.month + 1,
      from.day > lastDay ? lastDay : from.day,
    );
  }
}

class Yearly extends TaskRepeat {
  const Yearly();

  @override
  String get value => 'yearly';

  @override
  String get label => 'Yearly';

  @override
  DateTime next(DateTime from) {
    final lastDay = DateTime(from.year + 1, from.month + 1, 0).day;
    return DateTime(
      from.year + 1,
      from.month,
      from.day > lastDay ? lastDay : from.day,
    );
  }
}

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
  await database.saveRecord(
    RecordKind.tasks,
    {...fields, 'complete': 'yes', 'completedAt': dateValue(today)},
    id: task.id,
    expected: task.fields,
  );
  if (repeat == null) return;
  final next = _comesBackOn(
    repeat,
    repeatFromDone ? null : DateTime.tryParse(fields['date'] ?? ''),
    today,
  );
  final comesBackAs = await database.addRecord(RecordKind.tasks, {
    ...fields,
    'date': dateValue(next),
    'complete': 'no',
    'completedAt': '',
  });
  await database.takeListPlace(AppList.tasks, '${task.id}', '$comesBackAs');
});

/// When a task ticked off on [ticked] comes back, counted from [due], or from
/// the day it was ticked when that's null.
DateTime _comesBackOn(TaskRepeat repeat, DateTime? due, DateTime ticked) {
  var next = repeat.next(due ?? ticked);
  // A long-overdue task comes back once, on its next date from then.
  while (next.isBefore(ticked)) {
    next = repeat.next(next);
  }
  return next;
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
    for (final due in [DateTime.tryParse(fields['date'] ?? ''), null])
      dateValue(_comesBackOn(repeat, due, ticked)),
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
