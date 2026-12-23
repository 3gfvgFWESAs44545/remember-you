import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/features/reminders/reminder_messages.dart';
import 'package:remember_you/features/reminders/reminder_notifications.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase personal;
  late AppDatabase household;
  late List<MethodCall> calls;
  final date = dateValue(DateTime.now().add(const Duration(days: 10)));

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    personal = AppDatabase.withExecutor(NativeDatabase.memory());
    household = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: true,
    );
    await personal.initialize();
    await household.initialize();
    await personal.writeSetting('notifications', 'enabled');
    calls = [];
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    const zones = MethodChannel('flutter_timezone');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(zones, (_) async => 'Europe/London');
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'initialize' => true,
        'pendingNotificationRequests' || 'getActiveNotifications' => [],
        _ => null,
      };
    });
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(zones, null);
      debugDefaultTargetPlatformOverride = null;
      await personal.close();
      await household.close();
    });
  });

  Future<List<({String title, String body, String workspace})>>
  scheduled() async {
    calls.clear();
    await ReminderNotifications(
      household,
      settingsDatabase: personal,
      workspaceId: 'owner/shared-data',
    ).refresh();
    return [
      for (final call in calls)
        if (call.method == 'zonedSchedule')
          (
            title: call.arguments['title'] as String,
            body: call.arguments['body'] as String,
            workspace: decodeReminderLink(
              call.arguments['payload'] as String,
            )!.workspace,
          ),
    ];
  }

  Future<void> addBoxingDay(AppDatabase database, {bool gift = false}) async {
    await database.saveRecord(RecordKind.occasions, {
      'title': 'Boxing Day',
      'date': date,
      'recurrence': 'Yearly',
      'lead': '7 days before',
    });
    if (!gift) return;
    final occasion = (await database.loadRecords(RecordKind.occasions)).single;
    await database.saveRecord(RecordKind.gifts, {
      'title': 'Scarf',
      'person': 'Sam',
      'occasion': 'Boxing Day',
      'occasionId': '${occasion.id}',
      'occasionOccurrence': '0',
      'status': 'To buy',
      'visibility': 'Private surprise',
    });
  }

  test('an occasion the household also has is only counted there', () async {
    await addBoxingDay(personal, gift: true);
    await addBoxingDay(household);
    final reminders = await scheduled();
    expect(reminders, isNotEmpty);
    expect(reminders.map((r) => r.workspace).toSet(), {'owner/shared-data'});
    expect(reminders.where((r) => r.body.contains('bought')), isEmpty);
  });

  test('a reminder says who the missing gift is for', () async {
    await addBoxingDay(household, gift: true);
    final reminders = await scheduled();
    expect(reminders, isNotEmpty);
    for (final reminder in reminders) {
      expect(
        reminder.body,
        startsWith('0 of 1 gift bought. Still to buy for Sam. '),
      );
    }
  });

  test('personal records the household does not have still remind', () async {
    await addBoxingDay(household);
    await personal.saveRecord(RecordKind.renewals, {
      'title': 'Car insurance',
      'date': date,
      'recurrence': 'Yearly',
      'lead': '7 days before',
    });
    // The same name on another date is someone else's.
    await household.saveRecord(RecordKind.renewals, {
      'title': 'Car insurance',
      'date': dateValue(DateTime.now().add(const Duration(days: 90))),
      'recurrence': 'Yearly',
      'lead': '7 days before',
    });
    final reminders = await scheduled();
    expect(
      reminders.where(
        (r) => r.workspace == 'personal' && r.title.contains('Car insurance'),
      ),
      isNotEmpty,
    );
  });

  test('a record deleted after copying it in stops reminding', () async {
    await addBoxingDay(personal, gift: true);
    await personal.copyPersonalInto(household);
    final copy = (await household.loadRecords(RecordKind.occasions)).single;
    await household.deleteRecord(RecordKind.occasions, copy.id);
    expect(await scheduled(), isEmpty);

    // Something added to the personal lists since then still reminds.
    await personal.saveRecord(RecordKind.occasions, {
      'title': 'Book club party',
      'date': date,
      'recurrence': 'One-off',
      'lead': '7 days before',
    });
    final later = await scheduled();
    expect(later, isNotEmpty);
    expect(later.every((r) => r.title.contains('Book club party')), isTrue);
  });
}
