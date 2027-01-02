/// How something comes round again: a task once it's ticked off, or a Life
/// Admin item or occasion with a custom repeat.
///
/// Stored in a task's `repeat` field, or `recurrence` for the others, as `daily`, `every:3` (days),
/// `weekly:1,4` (ISO weekdays, Monday is 1), `monthly`, `yearly`, or one of
/// those with more to say:
///
/// - `weekly*4:6` and `monthly*2` come round every 4 weeks or 2 months.
/// - `monthly:3`, `monthly:last`, `monthly:2-5` and `monthly:1-weekend` are
///   for the 3rd, the last day, the second Friday and the first weekend.
/// - `yearly:9/2-6` is the second Saturday in September.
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
        if (detail == null) return Yearly(years: every, fromDone: fromDone);
        final parts = detail.split('/');
        final month = int.tryParse(parts.first) ?? 0;
        final on = parts.length == 2 ? MonthlyOn.parse(parts.last) : null;
        return on == null || month < 1 || month > 12
            ? null
            : Yearly(years: every, month: month, on: on, fromDone: fromDone);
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

  /// The next due date after the one on [from].
  ///
  /// One that was moved to another day still counts as the turn it was moved
  /// from, so the ones after it stay where they were.
  DateTime next(DateTime from);

  /// The next due date for one that was due on [due] and done on [done], when
  /// it's counted from the day it was done. Doing it early doesn't bring back
  /// the same turn.
  DateTime nextAfterDone(DateTime due, DateTime done) => _hasDays
      ? firstFrom(_dayAfter(due.isAfter(done) ? due : done))
      : next(done);

  /// Whether it falls on set days, whichever day it's counted from.
  bool get _hasDays => false;

  /// The first date on or after [day] that this can fall on.
  DateTime firstFrom(DateTime day) => day;

  /// Where something due on [date] goes when this is chosen for it: it stays
  /// if it fits, or moves to the first that does and hasn't gone by.
  DateTime fit(DateTime date, DateTime today) => firstFrom(date) == date
      ? date
      : firstFrom(date.isBefore(today) ? today : date);
}

DateTime _dayAfter(DateTime day) => DateTime(day.year, day.month, day.day + 1);

/// Days from [a] to [b], whatever the clocks do in between.
int _days(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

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
    // One moved to a nearby day belongs to the week of the day it's nearest.
    if (weekdays.length == 1) {
      final ahead = (weekdays.single - from.weekday) % 7;
      final moved = ahead > 3 ? ahead - 7 : ahead;
      return DateTime(from.year, from.month, from.day + moved + 7 * weeks);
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
  bool get _hasDays => weekdays.isNotEmpty;

  @override
  DateTime firstFrom(DateTime day) {
    if (weekdays.isEmpty) return day;
    var first = day;
    while (!weekdays.contains(first.weekday)) {
      first = _dayAfter(first);
    }
    return first;
  }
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

  /// The one [day] is, such as the second Saturday. The weekend it's part of,
  /// if it's in one.
  factory OnWeekday.of(DateTime day) {
    final weekend = day.weekday >= DateTime.saturday;
    final counted = day.weekday == DateTime.sunday
        ? DateTime(day.year, day.month, day.day - 1)
        : day;
    return OnWeekday(
      (counted.day - 1) ~/ 7 + 1,
      weekend ? OnWeekday.weekend : day.weekday,
    );
  }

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

  @override
  bool get _hasDays => on != null;

  /// Once every [months]. [from] is its own month's turn, unless it comes
  /// before that turn and nearer to the last one: 30 January's moved to
  /// 1 February is still January's, and leaves February's to do.
  @override
  DateTime next(DateTime from) {
    final on = this.on ?? OnDate(from.day);
    final here = on.inMonth(from.year, from.month);
    final before = on.inMonth(from.year, from.month - 1);
    final month = from.isBefore(here) && _days(before, from) < _days(from, here)
        ? before
        : here;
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
  const Yearly({this.years = 1, this.month, this.on, super.fromDone})
    : assert((month == null) == (on == null));
  final int years;

  /// The month and the day in it, or null for the same day as the due date.
  final int? month;
  final MonthlyOn? on;

  static const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  int get every => years;

  @override
  String get _pattern =>
      'yearly${years == 1 ? '' : '*$years'}'
      '${on == null ? '' : ':$month/${on!.value}'}';

  @override
  String get _label {
    final often = _everyLabel(years, 'Yearly', 'years');
    return switch (on) {
      null => often,
      OnDate(:final day) when day != OnDate.last =>
        '$often on $day ${months[month! - 1]}',
      OnDate(:final label) => '$often on the $label of ${months[month! - 1]}',
      OnWeekday(:final label) =>
        '$often on the $label in ${months[month! - 1]}',
    };
  }

  @override
  TaskRepeat withDayOf(DateTime due) => on == null && fromDone == false
      ? Yearly(
          years: years,
          month: due.month,
          on: OnDate(due.day),
          fromDone: false,
        )
      : this;

  @override
  bool get _hasDays => on != null;

  DateTime _inYear(int year) => on!.inMonth(year, month!);

  /// The turn [from] belongs to is the last one before it, or one up to a
  /// month after it that it was brought forward from.
  @override
  DateTime next(DateTime from) {
    if (on == null) {
      return OnDate(from.day).inMonth(from.year + years, from.month);
    }
    final turn = [
      _inYear(from.year + 1),
      _inYear(from.year),
      _inYear(from.year - 1),
    ].firstWhere((turn) => _days(from, turn) <= 31);
    return _inYear(turn.year + years);
  }

  @override
  DateTime firstFrom(DateTime day) {
    if (on == null) return day;
    final counted = on!._counted(day);
    if (_inYear(counted.year) == counted) return day;
    final here = _inYear(day.year);
    return here.isBefore(day) ? _inYear(day.year + 1) : here;
  }

  /// Choosing another day in the same year shouldn't skip that year.
  @override
  DateTime fit(DateTime date, DateTime today) {
    if (on == null || firstFrom(date) == date) return date;
    final here = _inYear(date.year);
    return here.isBefore(today) ? super.fit(date, today) : here;
  }
}
