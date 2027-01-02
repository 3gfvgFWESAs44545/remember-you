import 'dart:convert';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/repeat_options.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/keep_in_touch.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/data/occasion_rollover.dart';
import 'package:remember_you/data/record_fields.dart';
import 'package:remember_you/data/task_repeat.dart';
import 'package:remember_you/features/occasions/planning_page.dart';
import 'package:remember_you/features/people/people_gifts.dart';
import 'package:remember_you/sync/household_sync.dart';

const _repository = 'example/household-data';
const _token = 'github_pat_shared';
const _data = 'remember-you-household.json';
const _members = 'remember-you-members.json';
const _versions = 'remember-you-versions.json';

/// A private household repository. Everyone shares one token, whose GitHub
/// account isn't the repository's owner, as when someone joins with a code.
class _GitHub {
  final files = <String, Object?>{};
  final shas = <String, int>{};
  final writes = <String>[];

  /// Runs just before a file is saved, as if another phone got in first.
  void Function(String file)? beforeWrite;

  void put(String file, Object? json) {
    files[file] = json;
    shas[file] = (shas[file] ?? 0) + 1;
  }

  Map<String, dynamic> read(String file) =>
      jsonDecode(jsonEncode(files[file])) as Map<String, dynamic>;

  late final client = MockClient((request) async {
    final path = request.url.path;
    if (path == '/user') return http.Response('{"login":"alex"}', 200);
    if (path == '/repos/$_repository') {
      return http.Response('{"id":1,"private":true,"archived":false}', 200);
    }
    if (path.endsWith('/collaborators')) return http.Response('[]', 200);
    if (!path.contains('/contents/')) return http.Response('{}', 404);
    final file = path.split('/').last;
    if (request.method == 'PUT') {
      beforeWrite?.call(file);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['sha'] != shas[file]?.toString()) {
        return http.Response('{}', 409);
      }
      writes.add(file);
      put(
        file,
        jsonDecode(utf8.decode(base64Decode(body['content'] as String))),
      );
      return http.Response('{}', 200);
    }
    if (!files.containsKey(file)) return http.Response('{}', 404);
    return http.Response(
      jsonEncode({
        'encoding': 'base64',
        'sha': '${shas[file]}',
        'content': base64Encode(utf8.encode(jsonEncode(files[file]))),
      }),
      200,
    );
  });
}

Future<AppDatabase> _phone() async {
  final database = AppDatabase.withExecutor(
    NativeDatabase.memory(),
    isHousehold: true,
  );
  await database.initialize();
  return database;
}

Future<void> _sync(
  _GitHub github,
  AppDatabase phone,
  String? name, {
  bool owns = false,
  bool automatic = false,
}) => phone.syncHousehold(
  service: GitHubHouseholdSync(client: github.client),
  repository: _repository,
  token: _token,
  isOpen: () => true,
  includeOptionalLists: true,
  refreshMembership: !automatic,
  memberName: name,
  appVersion: '9.9.9',
  ownsHousehold: owns,
);

DateTime _day(String date) => DateTime.parse(date);
DateTime _plus(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);
int _between(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Any repeat that can be chosen, on set days.
TaskRepeat _anyRepeat(Random random) {
  final every = 1 + random.nextInt(random.nextBool() ? 1 : 14);
  final on = random.nextBool()
      ? OnDate(1 + random.nextInt(31))
      : OnWeekday(1 + random.nextInt(5), random.nextInt(8));
  return switch (random.nextInt(4)) {
    0 => EveryDays(every, fromDone: false),
    1 => Weekly(
      {for (var n = 0; n <= random.nextInt(4); n++) 1 + random.nextInt(7)},
      weeks: every,
      fromDone: false,
    ),
    2 => Monthly(months: every, on: on, fromDone: false),
    _ => Yearly(
      years: every,
      month: 1 + random.nextInt(12),
      on: on,
      fromDone: false,
    ),
  };
}

void main() {
  group('whatever is chosen', () {
    final random = Random(20270102);
    final cases = [
      for (var n = 0; n < 4000; n++)
        (_anyRepeat(random), _plus(DateTime(2024), random.nextInt(4000))),
    ];

    test('it is saved and read back the same', () {
      for (final (repeat, from) in cases) {
        final read = TaskRepeat.parse(repeat.value)!;
        expect(read.value, repeat.value);
        expect(read.label, repeat.label);
        expect(read.next(from), repeat.next(from));
      }
    });

    test('it starts on or after a day, and fits it', () {
      for (final (repeat, from) in cases) {
        final why = '${repeat.value} from $from';
        final first = repeat.firstFrom(from);
        expect(first.isBefore(from), isFalse, reason: why);
        expect(repeat.firstFrom(first), first, reason: why);
        final fitted = repeat.fit(from, _plus(from, -40));
        expect(repeat.firstFrom(fitted), fitted, reason: why);
        // An overdue one never moves to another day that has gone by.
        final later = repeat.fit(from, _plus(from, 40));
        expect(
          later == from || !later.isBefore(_plus(from, 40)),
          isTrue,
          reason: why,
        );
      }
    });

    test('the next ones always move on, and keep to the same days', () {
      for (final (repeat, from) in cases) {
        var due = repeat.firstFrom(from);
        for (var turn = 0; turn < 8; turn++) {
          final next = repeat.next(due);
          final why = '${repeat.value} after $due';
          expect(next.isAfter(due), isTrue, reason: why);
          expect(repeat.firstFrom(next), next, reason: why);
          switch (repeat) {
            case EveryDays(:final days):
              expect(_between(due, next), days, reason: why);
            case Weekly(weekdays: final days, :final weeks)
                when days.length == 1:
              expect(_between(due, next), 7 * weeks, reason: why);
            case Monthly(:final months) when turn > 0:
              expect(
                next.year * 12 + next.month - due.year * 12 - due.month,
                months,
                reason: why,
              );
            case Yearly(:final years) when turn > 0:
              expect(next.year - due.year, years, reason: why);
            case _:
          }
          due = next;
        }
      }
    });

    test('moving one by a few days leaves the next where it was', () {
      for (final (repeat, from) in cases) {
        if (repeat is EveryDays) continue;
        if (repeat is Weekly && repeat.weekdays.length > 1) continue;
        // A turn in the middle, so a weekend's Sunday isn't the first.
        final due = repeat.next(repeat.firstFrom(from));
        for (final moved in [1, 2, 3]) {
          expect(
            repeat.next(_plus(due, moved)),
            repeat.next(due),
            reason: '${repeat.value} on $due moved $moved days later',
          );
        }
      }
    });

    test('doing it early or late never brings back the same turn', () {
      for (final (repeat, from) in cases) {
        final due = repeat.firstFrom(from);
        for (final done in [-2, 0, 5]) {
          final next = repeat.nextAfterDone(due, _plus(due, done));
          if (repeat is EveryDays) continue;
          expect(
            next.isAfter(due) && next.isAfter(_plus(due, done)),
            isTrue,
            reason: '${repeat.value} due $due done $done',
          );
        }
      }
    });
  });

  test('awkward dates come round where they should', () {
    for (final (value, from, next, label) in [
      // Leap days, and months without a 31st.
      ('yearly:2/29', '2028-02-29', '2029-02-28', 'Yearly on 29 February'),
      ('yearly:2/29', '2031-02-28', '2032-02-29', 'Yearly on 29 February'),
      (
        'yearly*4:2/last',
        '2028-02-29',
        '2032-02-29',
        'Every 4 years on the last day of February',
      ),
      ('monthly:30', '2027-01-30', '2027-02-28', 'Monthly on the 30th'),
      ('monthly:30', '2027-02-28', '2027-03-30', 'Monthly on the 30th'),
      // Get-togethers on a weekday.
      (
        'yearly:9/2-6',
        '2026-09-12',
        '2027-09-11',
        'Yearly on the second Saturday in September',
      ),
      (
        'yearly:12/last-weekend',
        '2026-12-26',
        '2027-12-25',
        'Yearly on the last weekend in December',
      ),
      // Moved across a month or a year, and brought forward over New Year.
      (
        'monthly:last-6',
        '2027-02-01',
        '2027-02-27',
        'Monthly on the last Saturday',
      ),
      (
        'monthly:1-weekend',
        '2027-02-20',
        '2027-03-06',
        'Monthly on the first weekend',
      ),
      ('weekly*4:6', '2027-02-01', '2027-02-27', 'Every 4 weeks on Saturday'),
      ('weekly*4:6', '2027-01-28', '2027-02-27', 'Every 4 weeks on Saturday'),
      ('yearly:12/30', '2027-01-04', '2027-12-30', 'Yearly on 30 December'),
      ('yearly:1/3', '2026-12-30', '2028-01-03', 'Yearly on 3 January'),
      // Across the clocks going forward and back.
      ('daily', '2027-03-28', '2027-03-29', 'Daily'),
      ('weekly*4:7', '2027-10-10', '2027-11-07', 'Every 4 weeks on Sunday'),
    ]) {
      final repeat = TaskRepeat.parse(value)!;
      expect(repeat.next(_day(from)), _day(next), reason: '$value from $from');
      expect(repeat.label, label);
    }
    for (final value in [
      'yearly:13/1',
      'yearly:2',
      'yearly:0/1',
      'yearly:2/',
      'yearly:2/1/1',
      'Yearly',
      'Monthly',
      'Custom',
      'One-off',
    ]) {
      expect(TaskRepeat.parse(value), isNull, reason: value);
    }
  });

  test('another day in the same year is not put off for a year', () {
    final repeat = TaskRepeat.parse('yearly:9/1-6')!;
    expect(
      repeat.fit(_day('2027-09-11'), _day('2027-01-02')),
      _day('2027-09-04'),
    );
    expect(
      repeat.fit(_day('2027-09-11'), _day('2027-09-06')),
      _day('2028-09-02'),
    );
  });

  group('an occasion with a custom repeat', () {
    test('moves on by itself, however long the app stayed shut', () {
      Map<String, String> moved(
        String recurrence,
        String date,
        String today, {
        Map<String, String> more = const {},
      }) => movedOnOccasion({
        'title': 'Book club',
        'date': date,
        'recurrence': recurrence,
        ...more,
      }, _day(today))!;

      final yearly = moved('yearly:9/2-6;due', '2026-09-12', '2026-09-13');
      expect(yearly['date'], '2027-09-11');
      expect(readPlanHistory(yearly['planHistory']), hasLength(1));

      final late = moved('monthly:1-weekend;due', '2027-01-02', '2027-04-10');
      expect(late['date'], '2027-05-01');
      expect(late['occasionOccurrence'], '4');
      // Nothing was planned, so there's nothing to look back on.
      expect(late['planHistory'], isNull);

      final noted = moved(
        'weekly*2:4;due',
        '2027-01-07',
        '2027-01-08',
        more: {'notes': 'Bring cake'},
      );
      expect(noted['date'], '2027-01-21');
      expect(readPlanHistory(noted['planHistory']).single.notes, 'Bring cake');
      expect(noted['notes'], '');
      expect(movedOnOccasion(noted, _day('2027-01-21')), isNull);
    });

    test('is offered for gifts on its next date', () {
      final fields = {
        'title': 'Family get-together',
        'date': '2026-09-12',
        'recurrence': 'yearly:9/2-6;due',
      };
      expect(nextOccasionDate(fields, _day('2027-01-02')), _day('2027-09-11'));
    });
  });

  group('on the editor', () {
    Future<AppDatabase> open(
      WidgetTester tester,
      RecordKind kind, {
      Map<String, String>? record,
    }) async {
      await tester.binding.setSurfaceSize(const Size(420, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        if (record != null) await database.saveRecord(kind, record);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: PlanningPage(
            database: database,
            kind: kind,
            title: kind == RecordKind.renewals ? 'Life Admin' : 'Occasions',
            icon: Icons.event_repeat,
            tint: Colors.blue,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return database;
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> choose(WidgetTester tester, String from, String to) async {
      await tap(tester, find.text(from).last);
      await tester.tap(find.text(to).last);
      await tester.pumpAndSettle();
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    testWidgets('an occasion stays yearly unless Custom is wanted', (
      tester,
    ) async {
      final date = DateTime(today.year + 1, 9, 12);
      final database = await open(
        tester,
        RecordKind.occasions,
        record: {
          'title': 'Family get-together',
          'date': dateValue(date),
          'recurrence': 'Yearly',
        },
      );
      await tap(tester, find.text('Family get-together'));
      await tap(tester, find.byTooltip('Edit Family get-together'));
      expect(find.byType(RepeatSummary), findsNothing);

      // Cancelled, it's still yearly.
      await choose(tester, 'Yearly', 'Custom…');
      // It happens whether or not anyone ticks it off.
      expect(find.text('Count the next one from'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('repeat-unit')));
      await tester.pumpAndSettle();
      expect(find.text('day'), findsNothing);
      await tester.tap(find.text('year').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(find.text('Yearly'), findsOneWidget);

      await choose(tester, 'Yearly', 'Custom…');
      await tap(tester, find.text('A weekday or weekend'));
      for (final (key, label) in [
        ('repeat-week', 'second'),
        ('repeat-weekday', 'Saturday'),
      ]) {
        await tap(tester, find.byKey(ValueKey(key)));
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }
      await tap(tester, find.text('Done'));
      expect(
        find.text('Yearly on the second Saturday in September'),
        findsOneWidget,
      );
      // Dates in other years say which year.
      expect(find.textContaining('${date.year + 2}'), findsOneWidget);
      await tap(tester, find.text('Save'));
      final saved = (await database.loadRecords(
        RecordKind.occasions,
      )).single.fields;
      expect(saved['recurrence'], 'yearly:9/2-6;due');
      expect(
        saved['date'],
        dateValue(const OnWeekday(2, 6).inMonth(date.year, 9)),
      );
    });

    testWidgets('a boiler service can count from the day it was done', (
      tester,
    ) async {
      final due = _plus(today, -20);
      final database = await open(
        tester,
        RecordKind.renewals,
        record: {
          'title': 'Boiler service',
          'date': dateValue(due),
          'recurrence': 'Yearly',
        },
      );
      await tap(tester, find.text('Boiler service'));
      await tap(tester, find.byTooltip('Edit Boiler service'));
      await choose(tester, 'Yearly', 'Custom…');
      await tap(tester, find.text('The day I do it'));
      await tap(tester, find.text('Done'));
      await tap(tester, find.text('Save'));
      var saved = (await database.loadRecords(
        RecordKind.renewals,
      )).single.fields;
      expect(saved['recurrence'], 'yearly;done');
      expect(saved['date'], dateValue(due));
      expect(find.text('Yearly, from when it’s done'), findsOneWidget);

      await tap(tester, find.text('Mark as renewed'));
      await tap(tester, find.text('Save'));
      saved = (await database.loadRecords(RecordKind.renewals)).single.fields;
      expect(
        saved['date'],
        dateValue(const Yearly(fromDone: true).next(today)),
      );
    });

    testWidgets('a renewal done early keeps to its schedule', (tester) async {
      const repeat = Monthly(
        months: 3,
        on: OnWeekday(1, DateTime.monday),
        fromDone: false,
      );
      final due = repeat.firstFrom(_plus(today, 10));
      final database = await open(
        tester,
        RecordKind.renewals,
        record: {
          'title': 'Water filter',
          'date': dateValue(due),
          'recurrence': repeat.value,
        },
      );
      await tap(tester, find.text('Water filter'));
      expect(find.text('Every 3 months on the first Monday'), findsOneWidget);
      await tap(tester, find.text('Mark as renewed'));
      await tap(tester, find.text('Save'));
      expect(
        (await database.loadRecords(RecordKind.renewals)).single.fields['date'],
        dateValue(repeat.next(due)),
      );
    });

    testWidgets('an older choice that is not in the list still opens', (
      tester,
    ) async {
      await open(
        tester,
        RecordKind.occasions,
        record: {
          'title': 'Club night',
          'date': dateValue(_plus(today, 5)),
          'recurrence': 'Monthly',
        },
      );
      await tap(tester, find.text('Club night'));
      await tap(tester, find.byTooltip('Edit Club night'));
      expect(find.text('Monthly'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test('a keep in touch gap reads back as it was chosen', () {
    for (final unit in GapUnit.values) {
      for (var count = 1; count <= unit.most; count++) {
        final days = count * unit.days;
        expect(days, inInclusiveRange(1, 365));
        final split = splitGap(days);
        expect(split.count * split.unit.days, days);
        if (unit != GapUnit.day) expect(split, (count: count, unit: unit));
      }
    }
    expect([7, 14, 30, 90, 42, 180, 10, 1].map(keepInTouchGapLabel), [
      'Every week',
      'Every 2 weeks',
      'Every month',
      'Every 3 months',
      'Every 6 weeks',
      'Every 6 months',
      'Every 10 days',
      'Every day',
    ]);
  });

  group('in a household', () {
    test('custom repeats reach the other phone and back', () async {
      final github = _GitHub()
        ..put(_data, {'version': householdDataVersion, 'entries': <Object>[]})
        ..put(_members, {
          'version': 1,
          'members': ['Robin', 'Sam'],
        })
        ..put(_versions, {'version': 1, 'members': <String, Object>{}});
      final robin = await _phone();
      final sam = await _phone();
      addTearDown(robin.close);
      addTearDown(sam.close);
      await robin.saveRecord(RecordKind.occasions, {
        'title': 'Get-together',
        'date': '2099-09-12',
        'recurrence': 'yearly:9/2-6;due',
      });
      await robin.saveRecord(RecordKind.renewals, {
        'title': 'Boiler service',
        'date': '2099-03-01',
        'recurrence': 'yearly;done',
        'visibility': 'Household',
      });
      await robin.saveRecord(RecordKind.tasks, {
        'title': 'Check the car',
        'date': '2099-01-03',
        'repeat': 'monthly:1-weekend;due',
        'complete': 'no',
      });
      await _sync(github, robin, 'Robin', owns: true);
      await _sync(github, sam, 'Sam');
      expect(
        (await sam.loadRecords(
          RecordKind.occasions,
        )).single.fields['recurrence'],
        'yearly:9/2-6;due',
      );
      expect(
        (await sam.loadRecords(
          RecordKind.renewals,
        )).single.fields['recurrence'],
        'yearly;done',
      );

      // Sam ticks the task off, and Robin puts it back.
      await setTaskDone(
        sam,
        (await sam.loadRecords(RecordKind.tasks)).single,
        true,
      );
      await _sync(github, sam, 'Sam');
      await _sync(github, robin, 'Robin', owns: true);
      final done = (await robin.loadRecords(
        RecordKind.tasks,
      )).singleWhere((task) => task.fields['complete'] == 'yes');
      await setTaskDone(robin, done, false);
      await _sync(github, robin, 'Robin', owns: true);
      await _sync(github, sam, 'Sam');
      for (final phone in [robin, sam]) {
        final task = (await phone.loadRecords(RecordKind.tasks)).single.fields;
        expect(task['date'], '2099-01-03');
        expect(task['complete'], 'no');
      }
    });

    test('a task both ticked off between syncs comes back once', () async {
      final github = _GitHub()
        ..put(_data, {'version': householdDataVersion, 'entries': <Object>[]})
        ..put(_members, {
          'version': 1,
          'members': ['Robin', 'Sam'],
        })
        ..put(_versions, {'version': 1, 'members': <String, Object>{}});
      final robin = await _phone();
      final sam = await _phone();
      addTearDown(robin.close);
      addTearDown(sam.close);
      await robin.saveRecord(RecordKind.tasks, {
        'title': 'Put the bins out',
        'date': '2099-01-06',
        'repeat': 'weekly:2;due',
        'complete': 'no',
      });
      await _sync(github, robin, 'Robin', owns: true);
      await _sync(github, sam, 'Sam');
      for (final phone in [robin, sam]) {
        await setTaskDone(
          phone,
          (await phone.loadRecords(RecordKind.tasks)).single,
          true,
        );
      }
      for (var round = 0; round < 2; round++) {
        await _sync(github, robin, 'Robin', owns: true);
        await _sync(github, sam, 'Sam');
      }
      for (final phone in [robin, sam]) {
        final open = (await phone.loadRecords(
          RecordKind.tasks,
        )).where((task) => task.fields['complete'] != 'yes');
        expect(open.map((task) => task.fields['date']), ['2099-01-13']);
      }

      // Put back and ticked off again, it still comes back once.
      for (final done in [false, true]) {
        await setTaskDone(
          robin,
          (await robin.loadRecords(
            RecordKind.tasks,
          )).firstWhere((task) => task.fields['date'] == '2099-01-06'),
          done,
        );
        await _sync(github, robin, 'Robin', owns: true);
        await _sync(github, sam, 'Sam');
        for (final phone in [robin, sam]) {
          expect(
            [
              for (final task in await phone.loadRecords(RecordKind.tasks))
                if (task.fields['complete'] != 'yes') task.fields['date'],
            ],
            [done ? '2099-01-13' : '2099-01-06'],
          );
        }
      }
    });
  });
}
