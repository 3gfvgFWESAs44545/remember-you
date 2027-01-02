import 'repeat_rule.dart';

const easterRecurrence = 'Easter Sunday';

String dateValue(DateTime date) => date.toIso8601String().split('T').first;

enum OccasionPreset {
  christmas('Christmas', '25 December · yearly', 'Yearly'),
  easter('Easter', 'Western Easter Sunday · date varies', easterRecurrence),
  mothersDay('Mother’s Day', 'UK · Fourth Sunday of Lent', 'UK Mother’s Day'),
  usMothersDay(
    'Mother’s Day (US)',
    'US · Second Sunday of May',
    'US Mother’s Day',
  ),
  fathersDay(
    'Father’s Day',
    'UK and US · Third Sunday of June',
    'UK Father’s Day',
  ),
  newYear('New Year’s Day', '1 January · yearly', 'Yearly'),
  valentines('Valentine’s Day', '14 February · yearly', 'Yearly'),
  stPatricks('St Patrick’s Day', '17 March · yearly', 'Yearly'),
  halloween('Halloween', '31 October · yearly', 'Yearly'),
  bonfireNight('Bonfire Night', '5 November · yearly', 'Yearly'),
  thanksgiving(
    'Thanksgiving',
    'US · Fourth Thursday of November',
    'US Thanksgiving',
  ),
  boxingDay('Boxing Day', '26 December · yearly', 'Yearly');

  const OccasionPreset(this.title, this.description, this.recurrence);

  final String title;
  final String description;
  final String recurrence;

  static final calendarRules = Map<String, OccasionPreset>.unmodifiable({
    for (final preset in values)
      if (preset.recurrence != 'Yearly') preset.recurrence: preset,
  });

  DateTime inYear(int year) => switch (this) {
    christmas => DateTime(year, 12, 25),
    easter => gregorianEaster(year),
    mothersDay => _motheringSunday(year),
    usMothersDay => DateTime(
      year,
      5,
      8 + (7 - DateTime(year, 5, 1).weekday) % 7,
    ),
    fathersDay => DateTime(
      year,
      6,
      15 + (7 - DateTime(year, 6, 1).weekday) % 7,
    ),
    newYear => DateTime(year, 1, 1),
    valentines => DateTime(year, 2, 14),
    stPatricks => DateTime(year, 3, 17),
    halloween => DateTime(year, 10, 31),
    bonfireNight => DateTime(year, 11, 5),
    thanksgiving => DateTime(
      year,
      11,
      22 + (DateTime.thursday - DateTime(year, 11, 1).weekday) % 7,
    ),
    boxingDay => DateTime(year, 12, 26),
  };

  DateTime nextDate(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final date = inYear(today.year);
    return date.isBefore(today) ? inYear(today.year + 1) : date;
  }
}

DateTime _motheringSunday(int year) {
  final easter = gregorianEaster(year);
  return DateTime(year, easter.month, easter.day - 21);
}

// Gregorian Easter, using the Oudin algorithm published by the US Naval
// Observatory at https://aa.usno.navy.mil/faq/easter.
DateTime gregorianEaster(int year) {
  final century = year ~/ 100;
  final lunarCycle = year % 19;
  final correction = (century - 17) ~/ 25;
  final epact =
      (century -
          century ~/ 4 -
          (century - correction) ~/ 3 +
          19 * lunarCycle +
          15) %
      30;
  final adjustment =
      (epact ~/ 28) *
      (1 - (epact ~/ 28) * (29 ~/ (epact + 1)) * ((21 - lunarCycle) ~/ 11));
  final moon = epact - adjustment;
  final weekday = (year + year ~/ 4 + moon + 2 - century + century ~/ 4) % 7;
  final offset = moon - weekday;
  final month = 3 + (offset + 40) ~/ 44;
  final day = offset + 28 - 31 * (month ~/ 4);
  return DateTime(year, month, day);
}

/// The next due date [periods] times after [due], for a repeating date.
DateTime advanceDate(DateTime due, String recurrence, {int periods = 1}) {
  final preset = OccasionPreset.calendarRules[recurrence];
  if (preset != null) return preset.inYear(due.year + periods);
  if (TaskRepeat.parse(recurrence) case final repeat?) {
    var next = due;
    for (var turn = 0; turn < periods; turn++) {
      next = repeat.next(next);
    }
    return next;
  }
  final months = switch (recurrence) {
    'Yearly' => 12,
    'Every six months' => 6,
    'Quarterly' => 3,
    'Monthly' => 1,
    _ => throw ArgumentError.value(recurrence, 'recurrence'),
  };
  final nextMonth = DateTime(due.year, due.month + months * periods);
  final lastDay = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
  return DateTime(
    nextMonth.year,
    nextMonth.month,
    due.day > lastDay ? lastDay : due.day,
  );
}
