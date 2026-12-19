import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/birthday_dates.dart';
import 'package:remember_you/features/reminders/reminder_messages.dart';
import 'package:remember_you/features/reminders/reminder_notifications.dart';
import 'package:remember_you/features/reminders/reminder_rules.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only the assigned GitHub account receives the task alerts', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final home = AppDatabase.withExecutor(NativeDatabase.memory());
    final household = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: true,
    );
    addTearDown(home.close);
    addTearDown(household.close);
    await home.initialize();
    await household.initialize();
    await home.writeSetting('notifications', 'enabled');
    await household.writeSetting(householdLoginKey, 'Avery');
    await household.saveRecord(RecordKind.tasks, {
      'title': 'Buy paint',
      'assignedTo': 'Jordan',
      'date': '${DateTime.now().year + 1}-12-31',
    });
    await home.saveRecord(RecordKind.people, {'title': 'Robin'});
    final robin = (await home.loadRecords(RecordKind.people)).single;
    await home.writeSetting('showCatchUp', 'yes');
    await home.saveRecord(RecordKind.catchUp, {
      'title': 'Robin',
      'personId': '${robin.id}',
      'startedAt': dateValue(DateTime.now()),
      'remindAfterDays': '30',
    });
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    const zones = MethodChannel('flutter_timezone');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(zones, null);
    });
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
    final reminders = ReminderNotifications(
      household,
      settingsDatabase: home,
      workspaceId: 'owner/shared-data',
    );
    await reminders.refresh();
    expect(calls.where((c) => c.method == 'show'), isEmpty);
    // The catch-up nudge, then three weekly follow-ups.
    final visits = calls.where((c) => c.method == 'zonedSchedule').toList();
    expect(visits, hasLength(4));
    final visit = visits.first;
    expect(visit.arguments['title'], contains('Robin'));
    final visitLink = decodeReminderLink(visit.arguments['payload'] as String);
    expect(visitLink?.kind, RecordKind.catchUp);
    expect(visitLink?.workspace, 'personal');
    await household.writeSetting(householdLoginKey, 'jordan');
    calls.clear();
    await reminders.refresh();
    final assigned = calls.singleWhere((c) => c.method == 'show');
    expect(assigned.arguments['title'], '📌 New task for you');
    expect(assigned.arguments['body'], contains('Buy paint'));
    final assignedLink = decodeReminderLink(
      assigned.arguments['payload'] as String,
    );
    expect(assignedLink?.kind, RecordKind.tasks);
    expect(assignedLink?.workspace, 'owner/shared-data');
    expect(
      (await household.loadRecords(RecordKind.tasks)).single.id,
      assignedLink?.recordId,
    );
    expect(
      calls
          .where((c) => c.method == 'zonedSchedule')
          .map((c) => c.arguments['title']),
      contains('✅ Due today: Buy paint'),
    );
    calls.clear();
    await reminders.refresh();
    expect(calls.where((c) => c.method == 'show'), isEmpty);
    final task = (await household.loadRecords(RecordKind.tasks)).single;
    await household.saveRecord(RecordKind.tasks, {
      ...task.fields,
      'complete': 'yes',
    }, id: task.id);
    calls.clear();
    await reminders.refresh();
    // Only Robin's catch-up nudges are left.
    expect(
      calls
          .where((c) => c.method == 'zonedSchedule')
          .map((c) => c.arguments['title'] as String),
      everyElement(contains('Robin')),
    );
  });

  test('a complete birthday checklist skips remaining stages this year', () {
    timezone_data.initializeTimeZones();
    final zone = timezone.getLocation('Europe/London');
    final now = timezone.TZDateTime(zone, 2027, 4, 10);
    final person = (
      id: 14,
      fields: {
        'date': '1990-04-30',
        'birthdayTaskYear': '2027',
        'birthdayTasks': '[{"title":"Write card","done":true}]',
      },
    );
    final gift = (
      id: 26,
      fields: {
        'personId': '14',
        'birthdayGiftYear': '2027',
        'status': 'Bought',
      },
    );
    expect(
      reminderPlanComplete(RecordKind.people, person, [gift], now),
      isTrue,
    );
    expect(
      reminderPlanComplete(RecordKind.people, person, [
        (id: gift.id, fields: {...gift.fields, 'status': 'To buy'}),
      ], now),
      isFalse,
    );
    expect(
      stagedReminderTimes(RecordKind.people, person.fields, now, [
        30,
        14,
        7,
      ], planComplete: true).map((date) => date.year),
      [2028, 2028, 2028],
    );
  });

  test(
    'reminder stages use an item override before its category defaults',
    () async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      await database.writeSetting('reminderStages.renewals', '14');
      await database.writeSetting('reminderStages.mot', '30,14,7');
      final fields = {'title': 'MOT', 'date': '2027-04-30'};
      expect(await reminderStages(database, RecordKind.renewals, fields), [
        30,
        14,
        7,
      ]);
      expect(
        await reminderStages(database, RecordKind.renewals, {
          ...fields,
          'reminderStages': '2,0',
        }),
        [2, 0],
      );
      expect(
        await reminderStages(database, RecordKind.renewals, {
          ...fields,
          'reminderStages': 'off',
        }),
        isEmpty,
      );
      timezone_data.initializeTimeZones();
      final london = timezone.getLocation('Europe/London');
      final now = timezone.TZDateTime(london, 2027, 4, 7);
      expect(
        stagedReminderTimes(RecordKind.renewals, fields, now, [
          30,
          14,
          7,
        ]).map((date) => date.day),
        [16, 23],
      );
      expect(
        stagedReminderTimes(
          RecordKind.renewals,
          {...fields, 'complete': 'yes'},
          now,
          [30, 14, 7],
        ),
        isEmpty,
      );
    },
  );

  test(
    'phone reminders can retry Android initialization and turn off',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      await database.saveRecord(RecordKind.renewals, {
        'title': 'Sample insurance',
        'date': '${DateTime.now().year + 1}-12-31',
        'lead': '7 days before',
      });
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      const zoneChannel = MethodChannel('flutter_timezone');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(zoneChannel, null);
      });
      messenger.setMockMethodCallHandler(
        zoneChannel,
        (_) async => 'Europe/London',
      );
      var attempts = 0;
      final calls = <MethodCall>[];
      var active = <Map<String, Object>>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'initialize' && ++attempts == 1) {
          throw PlatformException(code: 'temporary_failure');
        }
        return switch (call.method) {
          'initialize' || 'requestNotificationsPermission' => true,
          'pendingNotificationRequests' => [],
          'getActiveNotifications' => active,
          _ => null,
        };
      });
      final notifications = ReminderNotifications(database);
      await expectLater(
        notifications.setEnabled(true),
        throwsA(isA<PlatformException>()),
      );
      expect(await notifications.enabled(), isFalse);
      expect(await notifications.setEnabled(true), isTrue);
      final scheduled = calls.singleWhere(
        (call) => call.method == 'zonedSchedule',
      );
      expect(
        scheduled.arguments['title'],
        startsWith('📋 Sample insurance is due'),
      );
      final renewal = decodeReminderLink(
        scheduled.arguments['payload'] as String,
      );
      expect(renewal?.kind, RecordKind.renewals);
      expect(
        renewal?.recordId,
        (await database.loadRecords(RecordKind.renewals)).single.id,
      );
      final reminderId = scheduled.arguments['id'] as int;
      active = [
        {'id': reminderId, 'channelId': 'remember_you_reminders'},
        {'id': 2147483647, 'channelId': 'remember_you_reminders'},
      ];
      calls.clear();
      await notifications.refresh();
      expect(
        calls
            .singleWhere((call) => call.method == 'zonedSchedule')
            .arguments['id'],
        reminderId,
      );
      expect(calls.any((call) => call.method == 'cancel'), isFalse);
      final reminder = (await database.loadRecords(RecordKind.renewals)).single;
      await database.saveRecord(RecordKind.renewals, {
        ...reminder.fields,
        'complete': 'yes',
      }, id: reminder.id);
      calls.clear();
      await notifications.refresh();
      expect(
        calls.singleWhere((call) => call.method == 'cancel').arguments['id'],
        reminderId,
      );
      await database.saveRecord(
        RecordKind.renewals,
        reminder.fields,
        id: reminder.id,
      );
      active = [];
      expect(await notifications.setEnabled(false), isTrue);
      expect(calls.last.method, 'cancelAll');
      expect(await notifications.enabled(), isFalse);
      expect(await notifications.showTestNotification(), isTrue);
      expect(calls.last.method, 'show');
      expect(calls.last.arguments['title'], 'Remember You test notification');
      expect(await notifications.enabled(), isFalse);

      final household = AppDatabase.withExecutor(
        NativeDatabase.memory(),
        isHousehold: true,
      );
      addTearDown(household.close);
      await household.initialize();
      await household.saveRecord(RecordKind.occasions, {
        'title': 'Shared dinner',
        'date': '${DateTime.now().year + 1}-12-15',
        'recurrence': 'One-off',
      });
      await database.writeSetting('reminderStages.occasions', '7,2');
      final both = ReminderNotifications(household, settingsDatabase: database);
      calls.clear();
      expect(await both.setEnabled(true), isTrue);
      final titles = calls
          .where((call) => call.method == 'zonedSchedule')
          .map((call) => call.arguments['title']);
      expect(
        titles,
        unorderedEquals([
          '📋 Sample insurance is due in a week',
          '🗓️ Shared dinner is in a week',
          '🗓️ Shared dinner is in 2 days',
        ]),
      );
      expect(await household.readSetting('notifications'), isNull);
    },
  );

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
