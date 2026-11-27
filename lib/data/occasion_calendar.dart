const easterRecurrence = 'Easter Sunday';

String dateValue(DateTime date) => date.toIso8601String().split('T').first;

enum OccasionPreset {
  christmas('Christmas', '25 December · yearly', 'Yearly'),
  easter('Easter', 'Western Easter Sunday · date varies', easterRecurrence),
  mothersDay('Mother’s Day', 'UK · Fourth Sunday of Lent', 'UK Mother’s Day'),
  fathersDay('Father’s Day', 'UK · Third Sunday of June', 'UK Father’s Day');

  const OccasionPreset(this.title, this.description, this.recurrence);

  final String title;
  final String description;
  final String recurrence;

  static final calendarRules = Map<String, OccasionPreset>.unmodifiable({
    for (final preset in values)
      if (preset != christmas) preset.recurrence: preset,
  });

  DateTime inYear(int year) => switch (this) {
    christmas => DateTime(year, 12, 25),
    easter => gregorianEaster(year),
    mothersDay => _motheringSunday(year),
    fathersDay => DateTime(
      year,
      6,
      15 + (7 - DateTime(year, 6, 1).weekday) % 7,
    ),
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
