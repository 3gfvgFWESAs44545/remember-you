import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/app/festive_art.dart';
import 'package:remember_you/app/festive_drawings.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/data/reminder_snooze.dart';
import 'package:remember_you/features/reminders/reminder_actions.dart';
import 'package:remember_you/features/reminders/reminder_messages.dart';
import 'package:remember_you/features/reminders/reminder_notifications.dart';

Future<List<Map<Object?, Object?>>> _schedule(AppDatabase database) async {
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
  return [
    for (final call in calls)
      if (call.method == 'zonedSchedule') call.arguments as Map,
  ];
}

List<Object?> _buttons(Map<Object?, Object?> scheduled) => [
  for (final action
      in ((scheduled['platformSpecifics'] as Map)['actions'] as List? ?? []))
    (action as Map)['title'],
];

/// The painted icon on a reminder.
Object? _icon(Map<Object?, Object?> scheduled) =>
    (scheduled['platformSpecifics'] as Map)['largeIcon'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime days(int count, [int hour = 0]) =>
      DateTime(today.year, today.month, today.day + count, hour);

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    database = AppDatabase.withExecutor(NativeDatabase.memory());
    await database.initialize();
    await database.writeSetting('notifications', 'enabled');
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await database.close();
  });

  test('snooze choices shrink as the day gets close', () {
    expect(snoozeChoices(RecordKind.occasions, 20), [
      ReminderAction.tomorrow,
      ReminderAction.nextWeek,
    ]);
    expect(snoozeChoices(RecordKind.occasions, 5), [
      ReminderAction.tomorrow,
      ReminderAction.dayBefore,
    ]);
    expect(snoozeChoices(RecordKind.people, 2), [
      ReminderAction.later,
      ReminderAction.tomorrow,
    ]);
    expect(snoozeChoices(RecordKind.renewals, 1), [ReminderAction.later]);
    expect(snoozeChoices(RecordKind.tasks, -3), [
      ReminderAction.tomorrow,
      ReminderAction.nextWeek,
    ]);
    expect(reminderButtons(RecordKind.people, 14).map((b) => b.$2), [
      'All sorted',
      'Tomorrow',
      'Next week',
    ]);
    expect(reminderButtons(RecordKind.renewals, 7).first.$2, 'Record renewal');
    expect(reminderButtons(RecordKind.tasks, 0).first.$2, 'Done');
    expect(snoozeTime(ReminderAction.dayBefore, now, due: days(5)), days(4, 9));
    expect(snoozeTime(ReminderAction.nextWeek, now), days(7, 9));
  });

  test(
    'task reminders: Done ticks it off, snoozes move the reminder',
    () async {
      await database.saveRecord(RecordKind.tasks, {
        'title': 'Book the boiler service',
        'date': dateValue(days(-2)),
        'repeat': 'yearly',
      });
      var task = (await database.loadRecords(RecordKind.tasks)).single;
      final link = (
        kind: RecordKind.tasks,
        recordId: task.id,
        workspace: 'personal',
      );

      // Overdue and unanswered: nudged weekly from its due day.
      var scheduled = await _schedule(database);
      expect(scheduled, hasLength(4));
      expect(scheduled.first['title'], '⏰ Overdue: Book the boiler service');
      expect(
        scheduled.first['scheduledDateTime'],
        startsWith(dateValue(days(5))),
      );
      expect(_buttons(scheduled.first), ['Done', 'Tomorrow', 'Next week']);

      final note = await applyReminderAction(
        database,
        link,
        ReminderAction.tomorrow,
        now,
      );
      expect(note?.title, '😴 Tomorrow it is');
      scheduled = await _schedule(database);
      expect(
        scheduled.first['scheduledDateTime'],
        startsWith('${dateValue(days(1))}T09:00'),
      );
      expect(
        scheduled[1]['scheduledDateTime'],
        startsWith('${dateValue(days(8))}T09:00'),
      );

      await applyReminderAction(database, link, ReminderAction.done, now);
      final tasks = await database.loadRecords(RecordKind.tasks);
      expect(tasks, hasLength(2));
      final done = tasks.singleWhere((t) => t.fields['complete'] == 'yes');
      expect(done.fields[remindAgainField], isNull);
      task = tasks.singleWhere((t) => t.fields['complete'] != 'yes');
      expect(task.fields[remindAgainField], isNull);
      expect(DateTime.parse(task.fields['date']!).isAfter(today), isTrue);
    },
  );

  test('occasion reminders get keener and stop once sorted', () async {
    await database.saveRecord(RecordKind.occasions, {
      'title': 'Milo’s party',
      'date': dateValue(days(10)),
      'recurrence': 'One-off',
      'tasks': writeOccasionTasks([
        planTask('Buy presents'),
        planTask('Order the cake', done: true),
      ]),
    });
    final party = (await database.loadRecords(RecordKind.occasions)).single;
    final link = (
      kind: RecordKind.occasions,
      recordId: party.id,
      workspace: 'personal',
    );

    // The usual week-before nudge, plus 3 days and a day before while
    // something's still to sort.
    var scheduled = await _schedule(database);
    expect(
      [for (final s in scheduled) s['title']],
      [
        // The painted icon stands in for the calendar emoji.
        'Milo’s party is in a week',
        '⏳ Only 3 days until Milo’s party',
        '🚨 Milo’s party is tomorrow!',
      ],
    );
    expect(_icon(scheduled[0]), 'festive_occasion_other');
    expect(_buttons(scheduled[0]), ['All sorted', 'Tomorrow', 'Day before']);
    expect(_buttons(scheduled[1]), ['All sorted', 'Tomorrow', 'Day before']);
    expect(_buttons(scheduled[2]), ['All sorted', 'In 3 hours']);

    // "Day before" skips the nudges until then.
    await applyReminderAction(database, link, ReminderAction.dayBefore, now);
    scheduled = await _schedule(database);
    expect(scheduled, hasLength(1));
    expect(
      scheduled.single['scheduledDateTime'],
      startsWith('${dateValue(days(9))}T09:00'),
    );
    expect(scheduled.single['title'], '🚨 Milo’s party is tomorrow!');

    // All sorted: no more reminders this time, and the plan is untouched.
    final note = await applyReminderAction(
      database,
      link,
      ReminderAction.sorted,
      now,
    );
    expect(note?.body, 'No more reminders about Milo’s party this time.');
    expect(await _schedule(database), isEmpty);
    final saved = (await database.loadRecords(RecordKind.occasions)).single;
    expect(readOccasionTasks(saved.fields['tasks']).first.done, isFalse);
  });

  test('plain reminders keep their emoji and have no painted icon', () async {
    await saveFestiveCards(database, false);
    addTearDown(() => festiveCards.value = true);
    await database.saveRecord(RecordKind.occasions, {
      'title': 'Christmas',
      'date': dateValue(days(10)),
      'recurrence': 'Yearly',
    });
    final scheduled = await _schedule(database);
    expect(scheduled, isNotEmpty);
    expect(_icon(scheduled.first), isNull);
    expect(scheduled.first['title'], isNot(startsWith('Christmas')));
  });

  test('every painted reminder icon is in the app, light and dark', () {
    for (final icon in festiveIcons.keys) {
      for (final folder in ['drawable-nodpi', 'drawable-night-nodpi']) {
        final file = '$folder/${reminderIconResource(icon)}.png';
        expect(
          File('android/app/src/main/res/$file').existsSync(),
          isTrue,
          reason: file,
        );
      }
    }
  });

  test('only occasions with a painted icon use one', () {
    String? icon(Map<String, String> fields) =>
        reminderIcon(RecordKind.occasions, fields);
    expect(icon({'title': 'Christmas'}), 'christmas');
    expect(icon({'title': 'Street party'}), 'occasion-other');
    expect(
      icon({'milestone': 'yes', 'title': 'Grandad', 'tone': 'gentle'}),
      isNull,
    );
    expect(reminderIcon(RecordKind.people, {'title': 'Milo'}), 'birthday');
    expect(reminderIcon(RecordKind.renewals, {'title': 'MOT'}), isNull);
  });

  test('a snooze is forgotten when the date it was about changes', () {
    final fields = {remindAgainField: remindAgainValue(days(1, 9), days(5))};
    expect(remindAgainAt(fields, days(5)), days(1, 9));
    expect(remindAgainAt(fields, days(40)), isNull);
  });

  test('birthday reminders sound keener when gifts are still to buy', () {
    const progress = (total: 2, left: 1, gifts: 1, bought: 0);
    expect(
      reminderMessage(
        kind: RecordKind.people,
        name: 'Milo',
        daysToGo: 1,
        seed: 0,
        progress: progress,
      ).title,
      '🚨 Milo’s birthday is tomorrow!',
    );
    expect(
      reminderMessage(
        kind: RecordKind.people,
        name: 'Milo',
        daysToGo: 3,
        seed: 0,
        progress: progress,
      ).title,
      '⏳ Only 3 days until Milo’s birthday',
    );
    expect(
      reminderMessage(
        kind: RecordKind.people,
        name: 'Milo',
        daysToGo: 14,
        seed: 0,
        progress: progress,
      ).title,
      '🎁 Milo’s birthday is in 2 weeks',
    );
  });
}
