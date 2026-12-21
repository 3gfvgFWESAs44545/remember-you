import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/milestones.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/features/occasions/planning_page.dart';
import 'package:remember_you/features/people/people_gifts.dart';
import 'package:remember_you/features/people/people_page.dart';
import 'package:remember_you/features/reminders/reminder_actions.dart';
import 'package:remember_you/features/reminders/reminder_messages.dart';
import 'package:remember_you/features/reminders/reminder_notifications.dart';
import 'package:remember_you/features/reminders/reminder_rules.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

Map<String, String> milo({
  String since = '2025-06-28',
  String who = 'person',
  String phrase = 'graduated uni',
  String starter = 'graduated',
  Map<String, String> extra = const {},
}) => {
  'milestone': 'yes',
  'person': 'Milo',
  'personId': '1',
  'who': who,
  'phrase': phrase,
  'starter': starter,
  'since': since,
  'recurrence': 'Yearly',
  ...extra,
};

ReminderMessage message(Map<String, String> fields, DateTime due, int days) =>
    reminderMessage(
      kind: RecordKind.occasions,
      name: milestoneSentence(fields),
      daysToGo: days,
      seed: 0,
      milestone: milestoneWords(fields, due),
    );

void main() {
  group('milestone words', () {
    test('read as a sentence about the right people', () {
      expect(milestoneSentence(milo()), 'Milo graduated uni');
      expect(
        milestoneSentence(
          milo(
            who: 'with',
            phrase: 'got married',
            extra: {'withPerson': 'Sam'},
          ),
        ),
        'Milo and Sam got married',
      );
      expect(
        milestoneSentence(milo(who: 'you', phrase: 'met')),
        'You and Milo met',
      );
      expect(
        milestoneHeadline(
          milo(who: 'you', phrase: 'met'),
          DateTime(2027, 6, 28),
        ),
        '2 years since you and Milo met',
      );
    });

    test('count years only when the year is known', () {
      final unknown = milo(since: '1900-06-28');
      expect(milestoneYearKnown(unknown), isFalse);
      expect(milestoneYears(unknown, DateTime(2026, 6, 28)), isNull);
      expect(
        milestoneHeadline(unknown, DateTime(2026, 6, 28)),
        'Milo graduated uni',
      );
      expect(milestoneYears(milo(), DateTime(2026, 6, 28)), 1);
      expect(isBigMilestoneYear(10), isTrue);
      expect(isBigMilestoneYear(3), isFalse);
    });
  });

  group('moving on', () {
    test('a milestone moves to next year the day after, keeping history', () {
      final fields = milo(
        extra: {
          'title': 'Milo graduated uni',
          'date': '2026-06-28',
          'occasionOccurrence': '2026',
          'tasks': writeOccasionTasks([(title: 'Send a card', done: true)]),
        },
      );
      // On the day itself, nothing changes.
      expect(movedOnMilestone(fields, DateTime(2026, 6, 28)), isNull);
      final moved = movedOnMilestone(fields, DateTime(2026, 6, 29))!;
      expect(moved['date'], '2027-06-28');
      expect(moved['occasionOccurrence'], '2027');
      expect(readOccasionTasks(moved['tasks']), [
        (title: 'Send a card', done: false),
      ]);
      final history = readPlanHistory(moved['planHistory']);
      expect(history.single.order, 2026);
      expect(history.single.tasks.single.done, isTrue);
    });

    test('a renamed person is renamed in the milestone too', () {
      final moved = movedOnMilestone(
        milo(
          extra: {
            'title': 'Milo graduated uni',
            'date': '2026-06-28',
            'occasionOccurrence': '2026',
          },
        ),
        DateTime(2026, 6, 1),
        names: {1: 'Miles'},
      )!;
      expect(moved['person'], 'Miles');
      expect(moved['title'], 'Miles graduated uni');
    });

    test('moveMilestonesOn saves the next anniversary', () async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, milo());
      expect(await moveMilestonesOn(database, now: DateTime(2026, 7, 1)), 1);
      final saved = (await database.loadRecords(RecordKind.occasions)).single;
      expect(saved.fields['date'], '2027-06-28');
      expect(saved.fields['title'], 'Milo graduated uni');
      expect(await moveMilestonesOn(database, now: DateTime(2026, 7, 1)), 0);
    });
  });

  group('reminders', () {
    final due = DateTime(2026, 6, 28);
    final weekday = const [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ][due.weekday - 1];

    test('count the years and say when', () {
      expect(
        message(milo(), due, 7).title,
        '🎓 A year since Milo graduated uni, in a week',
      );
      expect(
        message(milo(), due, 3).title,
        '🎓 A year on $weekday since Milo graduated uni',
      );
      expect(
        message(milo(), due, 0).title,
        '🎓 A year today since Milo graduated uni',
      );
      expect(
        message(milo(since: '2016-06-28'), due, 1).title,
        '🎉 10 years tomorrow since Milo graduated uni',
      );
    });

    test('without a year, mark the day', () {
      final unknown = milo(since: '1900-06-28');
      expect(
        message(unknown, due, 0).title,
        '🎓 On this day, Milo graduated uni',
      );
      expect(
        message(unknown, due, 14).title,
        '🎓 Coming up in 2 weeks: the day Milo graduated uni',
      );
    });

    test('hurry when gifts or plans are left', () {
      final urgent = reminderMessage(
        kind: RecordKind.occasions,
        name: 'Milo graduated uni',
        daysToGo: 3,
        seed: 0,
        progress: (total: 2, left: 1, gifts: 1, bought: 0),
        milestone: milestoneWords(milo(), due),
      );
      expect(
        urgent.title,
        '⏳ Only 3 days until a year since Milo graduated uni',
      );
    });

    test('gentle milestones never cheer, hurry or mention gifts', () {
      final gentle = milo(
        phrase: 'lost Grandad',
        starter: 'remembering',
        extra: {'tone': 'gentle'},
      );
      final early = reminderMessage(
        kind: RecordKind.occasions,
        name: 'Milo lost Grandad',
        daysToGo: 3,
        seed: 0,
        progress: (total: 1, left: 1, gifts: 1, bought: 0),
        milestone: milestoneWords(gentle, due),
      );
      expect(early.title, 'A year on $weekday since Milo lost Grandad');
      expect(early.body, 'You might want to check in with Milo.');
      final onTheDay = message(gentle, due, 0);
      expect(onTheDay.title, 'A year today since Milo lost Grandad');
      expect(onTheDay.body, contains('Milo'));
      expect(onTheDay.body, isNot(contains('gift')));
      expect(
        reminderButtons(RecordKind.occasions, 3, gentle: true).first.$2,
        'Done',
      );
      expect(reminderButtons(RecordKind.occasions, 3).first.$2, 'All sorted');
    });

    test('have their own schedule, on the day included', () async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      expect(reminderCategory(RecordKind.occasions, milo()), 'milestones');
      expect(await reminderStages(database, RecordKind.occasions, milo()), [
        30,
        14,
        7,
        0,
      ]);
      await database.writeSetting('reminderStages.milestones', '7');
      expect(await reminderStages(database, RecordKind.occasions, milo()), [7]);
      expect(
        await reminderStages(
          database,
          RecordKind.occasions,
          milo(extra: {'reminderStages': '14,0'}),
        ),
        [14, 0],
      );
    });

    test('book next year once this year has passed', () {
      timezone_data.initializeTimeZones();
      final london = timezone.getLocation('Europe/London');
      final now = timezone.TZDateTime(london, 2026, 7, 1, 12);
      final times = stagedReminderTimes(
        RecordKind.occasions,
        milo(extra: {'date': '2026-06-28'}),
        now,
        const [7, 0],
      );
      expect(times, [
        timezone.TZDateTime(london, 2027, 6, 21, 9),
        timezone.TZDateTime(london, 2027, 6, 28, 9),
      ]);
    });
  });

  test('milestones stay out of everyone’s gift occasions', () {
    final choices = giftOccasionChoices([
      (id: 7, fields: milo(extra: {'title': 'Milo graduated uni'})),
      (
        id: 8,
        fields: {
          'title': 'Mum and Dad’s anniversary',
          'date': '2026-09-01',
          'recurrence': 'Yearly',
        },
      ),
    ], today: DateTime(2026, 6, 1));
    final labels = choices.map((choice) => choice.label);
    expect(labels, contains('Mum and Dad’s anniversary'));
    expect(labels, isNot(contains('Milo graduated uni')));
  });

  testWidgets('add a milestone from someone’s page', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    late final int miloId;
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.people, {'title': 'Milo'});
      miloId = (await database.loadRecords(RecordKind.people)).single.id;
    });
    await tester.pumpWidget(
      MaterialApp(
        home: PersonPage(database: database, personId: miloId),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-milestone')));
    await tester.pumpAndSettle();
    expect(find.text('New milestone'), findsOneWidget);
    await tester.tap(find.text('Graduated'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('milestone-phrase')),
      'graduated uni',
    );
    await tester.tap(find.byKey(const ValueKey('milestone-day')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('milestone-month')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('June').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('milestone-year')),
      '2025',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('milestone-preview')), findsOneWidget);
    await tester.ensureVisible(find.text('Add milestone'));
    await tester.tap(find.text('Add milestone'));
    await tester.pumpAndSettle();

    final saved = (await tester.runAsync(
      () => database.loadRecords(RecordKind.occasions),
    ))!.single;
    expect(saved.fields['milestone'], 'yes');
    expect(saved.fields['title'], 'Milo graduated uni');
    expect(saved.fields['since'], '2025-06-05');
    expect(saved.fields['personId'], '$miloId');
    expect(find.text('Milo graduated uni'), findsOneWidget);

    // It opens as a milestone plan, which moves on by itself.
    await tester.tap(find.text('Milo graduated uni'));
    await tester.pumpAndSettle();
    expect(find.text('Milestone'), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('Edit milestone'), findsOneWidget);
    expect(find.text('Mark occasion complete'), findsNothing);
  });

  testWidgets('Occasions lists a milestone by its years', (tester) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, milo());
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'date': '${DateTime.now().year + 1}-12-25',
        'recurrence': 'Yearly',
      });
    });
    await tester.pumpWidget(
      MaterialApp(
        home: PlanningPage(
          database: database,
          kind: RecordKind.occasions,
          title: 'Occasions',
          icon: Icons.event_outlined,
          tint: Colors.white,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('since Milo graduated uni'), findsOneWidget);
    expect(find.text('Christmas'), findsOneWidget);
  });
}
