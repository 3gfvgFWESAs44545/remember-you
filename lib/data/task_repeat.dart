import 'occasion_calendar.dart';
import 'app_database.dart';
import 'extra_tools.dart';
import 'list_sort.dart';
import 'reminder_snooze.dart';

/// How a task comes back once it is ticked off.
///
/// Stored in a task's `repeat` field as `daily`, `every:3` (days),
/// `weekly:1,4` (ISO weekdays, Monday is 1), `monthly`, `yearly`, or one of
/// those with more to say:
///
/// - `weekly*4:6` and `monthly*2` come round every 4 weeks or 2 months.
/// - `monthly:3`, `monthly:last`, `monthly:2-5` and `monthly:1-weekend` are
///   for the 3rd, the last day, the second Friday and the first weekend.
/// - `;due` keeps to the schedule and `;done` counts from the day it's ticked
///   off. Without either, the Task list's own setting decides.
///
/// Empty means once.
sealed class TaskRepeat {
  const TaskRepeat({this.fromDone});

  /// Whether the next one is counted from the day it's ticked off, and not
  /// from its due date. Null leaves it to the Task list's setting.
  final bool? fromDone;

  static final _stored = RegExp(
    r'^(daily|every|weekly|monthly|yearly)(?:\*(\d+))?(?::(.*))?$',
  );

  static TaskRepeat? parse(String? value) {
    final parts = (value ?? '').trim().split(';');
    final match = _stored.firstMatch(parts.first);
    if (match == null || parts.length > 2) return null;
    final bool? fromDone;
    switch (parts.elementAtOrNull(1)) {
      case null:
        fromDone = null;
      case 'due':
        fromDone = false;
      case 'done':
        fromDone = true;
      default:
        return null;
    }
    final every = int.tryParse(match[2] ?? '1') ?? 0;
    if (every < 1 || every > maxEvery) return null;
    final detail = match[3];
    switch (match[1]) {
      case 'daily':
        return EveryDays(1, fromDone: fromDone);
      case 'every':
        final days = int.tryParse(detail ?? '') ?? 0;
        return days < 1 || days > 365
            ? null
            : EveryDays(days, fromDone: fromDone);
      case 'weekly':
        return Weekly(
          {
            for (final part in (detail ?? '').split(','))
              if (int.tryParse(part) case final day? when day >= 1 && day <= 7)
                day,
          },
          weeks: every,
          fromDone: fromDone,
        );
      case 'monthly':
        final on = detail == null ? null : MonthlyOn.parse(detail);
        return detail != null && on == null
            ? null
            : Monthly(months: every, on: on, fromDone: fromDone);
      default:
        return Yearly(years: every, fromDone: fromDone);
    }
  }

  /// The most days, weeks, months or years between two that can be chosen.
  static const maxEvery = 99;

  /// How many days, weeks, months or years there are between two.
  int get every;

  String get _pattern;
  String get _label;

  String get value => switch (fromDone) {
    null => _pattern,
    true => '$_pattern;done',
    false => '$_pattern;due',
  };

  String get label =>
      fromDone == true ? '$_label, from when it’s done' : _label;

  /// The same repeat with its day filled in when that follows the due date, so
  /// a task due on the 31st goes back to the 31st after February. Counting
  /// from the day it's ticked off leaves nothing to fill in.
  TaskRepeat withDayOf(DateTime due) => this;

  /// Its [label], naming the day it falls on when it's first due on [due].
  String labelFrom(DateTime due) => withDayOf(due).label;

  /// The next due date after [from].
  DateTime next(DateTime from);

  /// The first date on or after [day] that this can fall on.
  DateTime firstFrom(DateTime day) => day;
}

String _everyLabel(int every, String once, String many) =>
    every == 1 ? once : 'Every $every $many';

class EveryDays extends TaskRepeat {
  const EveryDays(this.days, {super.fromDone});
  final int days;

  @override
  int get every => days;

  @override
  String get _pattern => days == 1 ? 'daily' : 'every:$days';

  @override
  String get _label => _everyLabel(days, 'Daily', 'days');

  @override
  DateTime next(DateTime from) =>
      DateTime(from.year, from.month, from.day + days);
}

class Weekly extends TaskRepeat {
  const Weekly(this.weekdays, {this.weeks = 1, super.fromDone});

  /// ISO weekdays. Empty means the same weekday as the due date.
  final Set<int> weekdays;
  final int weeks;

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
  int get every => weeks;

  @override
  String get _pattern {
    final days = (weekdays.toList()..sort()).join(',');
    return 'weekly${weeks == 1 ? '' : '*$weeks'}${days.isEmpty ? '' : ':$days'}';
  }

  @override
  String get _label {
    final often = _everyLabel(weeks, 'Weekly', 'weeks');
    if (weekdays.isEmpty) return often;
    final sorted = weekdays.toList()..sort();
    final days = sorted.length == 1
        ? names[sorted.single - 1]
        : sorted.map((day) => names[day - 1].substring(0, 3)).join(', ');
    return weeks == 1 ? 'Every $days' : '$often on $days';
  }

  @override
  DateTime next(DateTime from) {
    if (weekdays.isEmpty) {
      return DateTime(from.year, from.month, from.day + 7 * weeks);
    }
    // The rest of this week, then the next week it's due.
    for (var day = from.weekday + 1; day <= 7; day++) {
      if (weekdays.contains(day)) {
        return DateTime(from.year, from.month, from.day + day - from.weekday);
      }
    }
    final first = weekdays.reduce((a, b) => a < b ? a : b);
    return DateTime(
      from.year,
      from.month,
      from.day + 7 * weeks + first - from.weekday,
    );
  }

  @override
  TaskRepeat withDayOf(DateTime due) => weekdays.isEmpty && fromDone == false
      ? Weekly({due.weekday}, weeks: weeks, fromDone: false)
      : this;

  @override
  DateTime firstFrom(DateTime day) =>
      weekdays.isEmpty || weekdays.contains(day.weekday)
      ? day
      : Weekly(weekdays).next(day);
}

/// The day in a month that a monthly task falls on.
sealed class MonthlyOn {
  const MonthlyOn();

  static MonthlyOn? parse(String text) {
    final parts = text.split('-');
    final last = parts.first == 'last';
    final number = last ? 0 : int.tryParse(parts.first) ?? -1;
    if (parts.length == 1) {
      if (last) return const OnDate(OnDate.last);
      return number < 1 || number > 31 ? null : OnDate(number);
    }
    final weekday = parts[1] == 'weekend'
        ? OnWeekday.weekend
        : int.tryParse(parts[1]) ?? -1;
    return parts.length > 2 ||
            number < 0 ||
            number > 4 ||
            weekday < 0 ||
            weekday > 7 ||
            (weekday == 0 && parts[1] != 'weekend')
        ? null
        : OnWeekday(last ? OnWeekday.last : number, weekday);
  }

  String get value;
  String get label;
  DateTime inMonth(int year, int month);

  /// The date that decides which month [day] counts towards.
  DateTime _counted(DateTime day) => day;
}

/// A day of the month, such as the 3rd. Shorter months use their last day.
class OnDate extends MonthlyOn {
  const OnDate(this.day);
  final int day;

  static const last = 31;

  @override
  String get value => day == last ? 'last' : '$day';

  @override
  String get label => day == last ? 'last day' : ordinal(day);

  @override
  DateTime inMonth(int year, int month) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > lastDay ? lastDay : day);
  }

  static String ordinal(int day) => switch (day) {
    1 || 21 || 31 => '${day}st',
    2 || 22 => '${day}nd',
    3 || 23 => '${day}rd',
    _ => '${day}th',
  };
}

/// Such as the second Friday, or the last weekend.
class OnWeekday extends MonthlyOn {
  const OnWeekday(this.week, this.weekday);

  /// 1 to 4, or [last].
  final int week;

  /// An ISO weekday, or [weekend], which is due on the Saturday.
  final int weekday;

  static const last = 5;
  static const weekend = 0;
  static const weeks = {
    1: 'first',
    2: 'second',
    3: 'third',
    4: 'fourth',
    last: 'last',
  };

  @override
  String get value =>
      '${week == last ? 'last' : week}-'
      '${weekday == weekend ? 'weekend' : weekday}';

  @override
  String get label =>
      '${weeks[week]} '
      '${weekday == weekend ? 'weekend' : Weekly.names[weekday - 1]}';

  @override
  DateTime inMonth(int year, int month) {
    final target = weekday == weekend ? DateTime.saturday : weekday;
    final lastDay = DateTime(year, month + 1, 0).day;
    var day = 1 + (target - DateTime(year, month).weekday) % 7;
    for (var n = 1; n < week && day + 7 <= lastDay; n++) {
      day += 7;
    }
    return DateTime(year, month, day);
  }

  // A Sunday belongs to the Saturday before, even in a new month.
  @override
  DateTime _counted(DateTime day) =>
      weekday == weekend && day.weekday == DateTime.sunday
      ? DateTime(day.year, day.month, day.day - 1)
      : day;
}

class Monthly extends TaskRepeat {
  const Monthly({this.months = 1, this.on, super.fromDone});
  final int months;

  /// Null means the same day of the month as the due date.
  final MonthlyOn? on;

  @override
  int get every => months;

  @override
  String get _pattern =>
      'monthly${months == 1 ? '' : '*$months'}'
      '${on == null ? '' : ':${on!.value}'}';

  @override
  String get _label {
    final often = _everyLabel(months, 'Monthly', 'months');
    return on == null ? often : '$often on the ${on!.label}';
  }

  @override
  TaskRepeat withDayOf(DateTime due) => on == null && fromDone == false
      ? Monthly(months: months, on: OnDate(due.day), fromDone: false)
      : this;

  /// Once every [months], whichever day of its month [from] is.
  @override
  DateTime next(DateTime from) {
    final on = this.on ?? OnDate(from.day);
    final month = on._counted(from);
    return on.inMonth(month.year, month.month + months);
  }

  @override
  DateTime firstFrom(DateTime day) {
    final on = this.on;
    if (on == null) return day;
    final counted = on._counted(day);
    final here = on.inMonth(counted.year, counted.month);
    if (here == counted) return day;
    return here.isAfter(day)
        ? here
        : on.inMonth(counted.year, counted.month + 1);
  }
}

class Yearly extends TaskRepeat {
  const Yearly({this.years = 1, super.fromDone});
  final int years;

  @override
  int get every => years;

  @override
  String get _pattern => 'yearly${years == 1 ? '' : '*$years'}';

  @override
  String get _label => _everyLabel(years, 'Yearly', 'years');

  @override
  DateTime next(DateTime from) =>
      OnDate(from.day).inMonth(from.year + years, from.month);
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
    repeat.fromDone ?? repeatFromDone
        ? null
        : DateTime.tryParse(fields['date'] ?? ''),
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

/// When a task ticked off on [ticked] comes back. It's counted from [due] to
/// keep to its schedule, or from the day it was ticked when that's null.
///
/// Ticking one off late doesn't use up the next: January's car check done in
/// February still leaves February's to do. When more than one has gone by,
/// only the latest comes back, so they don't pile up.
DateTime _comesBackOn(TaskRepeat repeat, DateTime? due, DateTime ticked) {
  var next = repeat.next(due ?? ticked);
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
