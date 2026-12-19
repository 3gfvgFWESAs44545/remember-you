import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/keep_in_touch.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/reminders/reminder_actions.dart';
import 'package:remember_you/features/reminders/reminder_messages.dart';
import 'package:remember_you/features/reminders/reminder_notifications.dart';

Future<List<MethodCall>> _schedule(AppDatabase database) async {
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  const zones = MethodChannel('flutter_timezone');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  messenger.setMockMethodCallHandler(zones, (_) async => 'Europe/London');
  messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call);
    return switch (call.method) {
      'initialize' => true,
      'pendingNotificationRequests' || 'getActiveNotifications' => [],
      _ => null,
    };
  });
  try {
    await ReminderNotifications(database, workspaceId: 'personal').refresh();
  } finally {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(zones, null);
  }
  return calls.where((call) => call.method == 'zonedSchedule').toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('old Catch Up visits carry over and only chosen ways count', () async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await database.initialize();
    await database.saveRecord(RecordKind.people, {'title': 'Sam Patel'});
    final sam = (await database.loadRecords(RecordKind.people)).single;
    // Saved by the old Catch Up list.
    await database.saveRecord(RecordKind.catchUp, {
      'title': 'Sam Patel',
      'personId': '${sam.id}',
      'startedAt': '2026-01-01',
      'visitDates': '["2026-10-25"]',
      'remindAfterDays': '30',
    });
    var keep = (await database.loadKeepInTouch())[sam.id]!;
    expect(keep.log.single.how, CatchUpWay.saw);
    expect(keep.due, DateTime(2026, 11, 24));
    expect(keep.daysLeft(DateTime(2026, 12, 12)), -18);

    // A message doesn't count unless messages are ticked.
    await database.logCatchUp(
      sam.id,
      DateTime(2026, 12, 1),
      CatchUpWay.messaged,
      'Asked about the gig',
    );
    keep = (await database.loadKeepInTouch())[sam.id]!;
    expect(keep.log.first.note, 'Asked about the gig');
    expect(keep.last, DateTime(2026, 10, 25));
    await database.saveKeepInTouch(
      sam,
      gapDays: 14,
      counts: {CatchUpWay.saw, CatchUpWay.messaged},
    );
    keep = (await database.loadKeepInTouch())[sam.id]!;
    expect(keep.last, DateTime(2026, 12, 1));
    expect(keep.due, DateTime(2026, 12, 15));
    expect(
      lastCatchUpLabel(keep, DateTime(2026, 12, 12)),
      'Messaged 11 days ago',
    );

    await database.stopKeepingInTouch(sam.id);
    expect(await database.loadKeepInTouch(), isEmpty);
  });

  test('nudges come one per person, or as a weekly round-up', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await database.initialize();
    await database.writeSetting('notifications', 'enabled');
    final today = DateTime.now();
    for (final name in ['Sam', 'Nana']) {
      await database.saveRecord(RecordKind.people, {'title': name});
    }
    for (final person in await database.loadRecords(RecordKind.people)) {
      await database.saveKeepInTouch(
        person,
        gapDays: 7,
        counts: defaultCatchUpWays,
        lastCatchUp: DateTime(today.year, today.month, today.day - 10),
      );
    }

    // One per person is the default, booked for the next four weeks so the
    // weekly follow-ups come even if the app isn't opened.
    var calls = await _schedule(database);
    expect(calls, hasLength(8));
    expect(
      calls.map((call) => call.arguments['title']).join(' '),
      allOf(contains('Sam'), contains('Nana')),
    );
    expect(
      calls.map((call) => call.arguments['body']).join(' '),
      contains('ago.'),
    );
    final buttons = [
      for (final action
          in (calls.first.arguments['platformSpecifics'] as Map)['actions']
              as List)
        (action as Map)['title'],
    ];
    expect(buttons, ['Already done', 'Tomorrow', 'Next week']);

    await database.writeSetting(keepInTouchNotifyKey, 'weekly');
    calls = await _schedule(database);
    expect(calls, hasLength(1));
    expect(calls.single.arguments['title'], contains('2 people'));

    await database.writeSetting(keepInTouchNotifyKey, 'off');
    expect(await _schedule(database), isEmpty);
  });

  test('catch-up buttons log it or put it off', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await database.initialize();
    await database.writeSetting('notifications', 'enabled');
    await database.saveRecord(RecordKind.people, {'title': 'Sam Patel'});
    final sam = (await database.loadRecords(RecordKind.people)).single;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime days(int count) =>
        DateTime(today.year, today.month, today.day + count);
    await database.saveKeepInTouch(
      sam,
      gapDays: 90,
      counts: {CatchUpWay.called, CatchUpWay.video},
      lastCatchUp: days(-100),
      lastHow: CatchUpWay.called,
    );

    // Remind tomorrow: the next nudge comes tomorrow, then weekly.
    var note = await applyCatchUpAction(
      database,
      sam.id,
      ReminderAction.tomorrow,
      now,
    );
    expect(note?.body, 'I’ll nudge you about Sam again tomorrow.');
    var keep = (await database.loadKeepInTouch())[sam.id]!;
    expect(keep.snoozedUntil, days(1));
    expect(keep.nextNudge, days(1));
    var calls = await _schedule(database);
    expect(calls, hasLength(4));
    final first = calls.first.arguments;
    expect(first['scheduledDateTime'], startsWith(dateValue(days(1))));
    expect(first['title'], contains('Sam'));
    expect(first['title'], isNot(contains('Patel')));
    expect(
      calls[1].arguments['scheduledDateTime'],
      startsWith(dateValue(days(8))),
    );

    // Remind next week.
    note = await applyCatchUpAction(
      database,
      sam.id,
      ReminderAction.nextWeek,
      now,
    );
    expect(note?.title, contains('Next week'));
    keep = (await database.loadKeepInTouch())[sam.id]!;
    expect(keep.nextNudge, days(7));

    // Already done: logged today as a way that counts, and the snooze goes.
    note = await applyCatchUpAction(database, sam.id, ReminderAction.done, now);
    expect(note?.body, contains('Next nudge in 3 months'));
    keep = (await database.loadKeepInTouch())[sam.id]!;
    expect(keep.log.first.date, today);
    expect(keep.log.first.how, CatchUpWay.called);
    expect(keep.snoozedUntil, isNull);
    expect(keep.due, days(90));
    expect(keep.nextNudge, days(90));

    // Nobody to nudge once keeping in touch is off.
    await database.stopKeepingInTouch(sam.id);
    expect(
      await applyCatchUpAction(database, sam.id, ReminderAction.done, now),
      isNull,
    );
  });

  test('catch-up nudges are personal and change as they repeat', () {
    final today = DateTime(2026, 12, 19);
    final last = (
      date: DateTime(2026, 9, 10),
      how: CatchUpWay.called,
      note: '',
    );
    final titles = <String>{};
    for (var seed = 0; seed < 5; seed++) {
      final due = catchUpMessage(
        person: 'Sam Patel',
        nudge: CatchUpNudge.due,
        seed: seed,
        today: today,
        last: last,
      );
      titles.add(due.title);
      expect(due.title, contains('Sam'));
      expect(due.title, isNot(contains('Patel')));
      expect(due.body, startsWith('You last called Sam 3 months ago.'));
    }
    expect(titles, hasLength(5));
    expect(
      catchUpMessage(
        person: 'Sam Patel',
        nudge: CatchUpNudge.again,
        seed: 0,
        today: today,
        last: last,
      ).title,
      contains('Still keen'),
    );
    expect(
      catchUpMessage(
        person: 'Nana',
        nudge: CatchUpNudge.snoozed,
        seed: 0,
        today: today,
      ).title,
      contains('Nana'),
    );
    expect(catchUpGapLabel(90), '3 months');
    expect(catchUpGapLabel(14), '2 weeks');
    expect(ReminderAction.fromId('reminderNextWeek'), ReminderAction.nextWeek);
    expect(ReminderAction.fromId('somethingElse'), isNull);
  });

  testWidgets('Home shows who is due a catch-up', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1200);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.people, {'title': 'Sam Patel'});
      final sam = (await database.loadRecords(RecordKind.people)).single;
      final today = DateTime.now();
      await database.saveKeepInTouch(
        sam,
        gapDays: 30,
        counts: defaultCatchUpWays,
        lastCatchUp: DateTime(today.year, today.month, today.day - 49),
      );
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Family dinner',
        'date': dateValue(DateTime(today.year, today.month, today.day + 3)),
        'recurrence': 'One-off',
      });
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-keep-in-touch')), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('It’s been 7 weeks since you saw Sam.'), findsOneWidget);
    await tester.tap(find.text('Sam'));
    await tester.pumpAndSettle();
    expect(find.text('Last saw Sam 7 weeks ago'), findsOneWidget);
  });
}
