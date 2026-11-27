import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/features/planning/planning_page.dart';
import 'package:remember_you/features/planning/birthday_dates.dart';
import 'package:remember_you/features/planning/reminder_notifications.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

void main() {
  test('Easter setup and completion follow the Gregorian calendar', () {
    expect(gregorianEaster(2026), DateTime(2026, 4, 5));
    expect(
      OccasionPreset.easter.nextDate(DateTime(2026, 4, 5, 18)),
      DateTime(2026, 4, 5),
    );
    expect(
      OccasionPreset.easter.nextDate(DateTime(2026, 4, 6)),
      DateTime(2027, 3, 28),
    );
    expect(
      advanceDate(DateTime(2027, 3, 28), easterRecurrence),
      DateTime(2028, 4, 16),
    );
  });

  test('UK parent holidays use their own calendar dates each year', () {
    const mothersDay = OccasionPreset.mothersDay;
    const fathersDay = OccasionPreset.fathersDay;
    expect(mothersDay.inYear(2026), DateTime(2026, 3, 15));
    expect(fathersDay.inYear(2026), DateTime(2026, 6, 21));
    expect(mothersDay.nextDate(DateTime(2026, 12)), DateTime(2027, 3, 7));
    expect(fathersDay.nextDate(DateTime(2026, 12)), DateTime(2027, 6, 20));
    expect(
      advanceDate(DateTime(2027, 3, 7), mothersDay.recurrence),
      DateTime(2028, 3, 26),
    );
    expect(
      advanceDate(DateTime(2027, 6, 20), fathersDay.recurrence),
      DateTime(2028, 6, 18),
    );
  });

  test(
    'birthday phone reminders schedule the next future alert at local 9 am',
    () {
      timezone_data.initializeTimeZones();
      final london = timezone.getLocation('Europe/London');
      const profile = {'date': '2000-02-29'};
      expect(
        reminderTime(
          RecordKind.people,
          profile,
          timezone.TZDateTime(london, 2027, 2, 1),
        ),
        timezone.TZDateTime(london, 2027, 2, 14, 9),
      );
      expect(
        reminderTime(
          RecordKind.people,
          profile,
          timezone.TZDateTime(london, 2027, 2, 14, 10),
        ),
        timezone.TZDateTime(london, 2028, 2, 15, 9),
      );
      expect(
        reminderTime(RecordKind.renewals, const {
          'date': '2027-04-12',
          'lead': '7 days before',
        }, timezone.TZDateTime(london, 2027, 3, 1)),
        timezone.TZDateTime(london, 2027, 4, 5, 9),
      );
      expect(
        reminderTime(RecordKind.occasions, const {
          'date': '2027-04-12',
          'complete': 'yes',
        }, timezone.TZDateTime(london, 2027, 3, 1)),
        isNull,
      );
    },
  );
  test(
    'birthdays include today and recur across year and leap-day boundaries',
    () {
      final birthday = DateTime(2000, 2, 29);
      expect(
        nextBirthday(birthday, DateTime(2027, 2, 28, 16)),
        DateTime(2027, 2, 28),
      );
      expect(
        nextBirthday(birthday, DateTime(2027, 3, 1)),
        DateTime(2028, 2, 29),
      );
      expect(
        nextBirthday(DateTime(2000, 1, 2), DateTime(2026, 12, 31)),
        DateTime(2027, 1, 2),
      );
    },
  );
  test('annual renewals keep the calendar date when possible', () {
    expect(
      advanceDate(DateTime(2026, 11, 25), 'Yearly'),
      DateTime(2027, 11, 25),
    );
    expect(advanceDate(DateTime(2028, 2, 29), 'Yearly'), DateTime(2029, 2, 28));
  });

  test('monthly and quarterly renewals clamp to the target month', () {
    expect(
      advanceDate(DateTime(2026, 1, 31), 'Monthly'),
      DateTime(2026, 2, 28),
    );
    expect(
      advanceDate(DateTime(2026, 1, 31), 'Monthly', periods: 2),
      DateTime(2026, 3, 31),
    );
    expect(
      advanceDate(DateTime(2026, 1, 31), 'Quarterly'),
      DateTime(2026, 4, 30),
    );
    expect(
      advanceDate(DateTime(2026, 10, 10), 'Every six months'),
      DateTime(2027, 4, 10),
    );
  });
}
