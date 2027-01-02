import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/data/occasion_rollover.dart';
import 'package:remember_you/data/task_assignment.dart';
import 'package:remember_you/data/task_repeat.dart';
import 'package:remember_you/features/lists/assignee.dart';
import 'package:remember_you/features/lists/optional_list_page.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/features/occasions/planning_page.dart';
import 'package:remember_you/features/reminders/reminder_messages.dart';
import 'package:remember_you/features/reminders/reminder_notifications.dart';
import 'package:remember_you/sync/household_sync.dart';

Future<AppDatabase> _phone(String name) async {
  final database = AppDatabase.withExecutor(
    NativeDatabase.memory(),
    isHousehold: true,
  );
  addTearDown(database.close);
  await database.initialize();
  await database.writeSetting(householdLoginKey, name);
  await database.writeSetting(householdMembersKey, '["Robin","sam-hub"]');
  return database;
}

String _inDays(int days) =>
    dateValue(DateUtils.addDaysToDate(DateTime.now(), days));

Future<List<OccasionTask>> _tasks(AppDatabase phone, RecordKind kind) async =>
    readOccasionTasks(
      (await phone.loadRecords(kind)).single.fields[kind == RecordKind.people
          ? 'birthdayTasks'
          : 'tasks'],
    );

Future<void> _openPlan(
  WidgetTester tester,
  AppDatabase database,
  RecordKind kind, {
  int? occasion,
  int? renewal,
  int? birthday,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 1200);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: PlanningPage(
        database: database,
        kind: kind,
        title: 'Plans',
        icon: Icons.event,
        tint: Colors.blue,
        openOccasionId: occasion,
        openRenewalId: renewal,
        openBirthdayId: birthday,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Taps the chip under a checklist task and picks [name] from the faces.
Future<void> _give(WidgetTester tester, String chip, String name) async {
  // Tapping anywhere on the row opens it, and that's where it's given.
  await tester.tap(find.byKey(ValueKey(chip)));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Who’s doing it'));
  await tester.pumpAndSettle();
  expect(find.text('Who’s doing it?'), findsOneWidget);
  await tester.tap(find.bySemanticsLabel(name).last);
  await tester.pumpAndSettle();
}

/// Stands in for Android's notifications, and lists what the app asks of it.
List<MethodCall> _notificationCalls(WidgetTester tester) {
  debugDefaultTargetPlatformOverride = TargetPlatform.android;
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  final calls = <MethodCall>[];
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  const zones = MethodChannel('flutter_timezone');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(zones, (_) async => 'Europe/London');
  messenger.setMockMethodCallHandler(channel, (call) async {
    calls.add(call);
    return switch (call.method) {
      'initialize' => true,
      'pendingNotificationRequests' || 'getActiveNotifications' => [],
      _ => null,
    };
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(zones, null);
  });
  return calls;
}

void main() {
  test('members go by the name on their page, with you first', () async {
    final phone = await _phone('Robin');
    await phone.saveRecord(RecordKind.people, {
      'title': 'Sam Patel',
      memberField: 'sam-hub',
    });
    final roster = await loadHouseholdRoster(phone);
    expect(roster.canAssign, isTrue);
    expect(roster.choices(), ['Robin', 'sam-hub']);
    // Someone who has left stays while they still have the task.
    expect(roster.choices('Jordan'), ['Robin', 'sam-hub', 'Jordan']);
    expect(roster.choices('SAM-HUB'), ['Robin', 'sam-hub']);
    expect(roster.nameOf('robin'), 'Me');
    expect(roster.nameOf('Sam-Hub'), 'Sam Patel');
    expect(roster.nameOf('Jordan'), 'Jordan');
    expect(HouseholdRoster.none.canAssign, isFalse);
    expect(
      const HouseholdRoster(me: 'Robin', members: ['robin']).canAssign,
      isFalse,
    );
  });

  test('an owner with a chosen name isn’t listed twice', () async {
    final phone = await _phone('');
    final files = <String, String>{};
    final service = GitHubHouseholdSync(
      client: MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/collaborators')) {
          return http.Response(
            jsonEncode([
              {'login': 'robin-hub', 'role_name': 'admin'},
              {'login': 'jordan-hub', 'role_name': 'write'},
            ]),
            200,
          );
        }
        if (path == '/repos/robin-hub/data') {
          return http.Response('{"id":1,"private":true}', 200);
        }
        if (request.method == 'PUT') {
          files[path] = jsonDecode(request.body)['content'] as String;
          return http.Response('{}', 201);
        }
        final content = files[path];
        return content == null
            ? http.Response('{}', 404)
            : http.Response(
                jsonEncode({
                  'encoding': 'base64',
                  'sha': 'a',
                  'content': content,
                }),
                200,
              );
      }),
    );
    await phone.syncHousehold(
      service: service,
      repository: 'robin-hub/data',
      token: 'github_pat_shared',
      isOpen: () => true,
      refreshMembership: true,
      memberName: 'Robin',
    );
    expect((await loadHouseholdRoster(phone)).choices(), [
      'Robin',
      'jordan-hub',
    ]);
  });

  test('whoever has a checklist task syncs and stays year to year', () async {
    final robin = await _phone('Robin');
    final sam = await _phone('sam-hub');
    await robin.saveRecord(RecordKind.occasions, {
      'title': 'Family dinner',
      'date': '2026-06-01',
      'recurrence': 'Yearly',
      'tasks': writeOccasionTasks([
        planTask('Order the cake', done: true, assignedTo: 'sam-hub'),
        planTask('Send invites'),
      ]),
    });
    await sam.applySharedHousehold(await robin.loadSharedHousehold());
    expect(await _tasks(sam, RecordKind.occasions), [
      planTask('Order the cake', done: true, assignedTo: 'sam-hub'),
      planTask('Send invites'),
    ]);

    await moveOccasionsOn(sam, now: DateTime(2026, 6, 2));
    expect(await _tasks(sam, RecordKind.occasions), [
      planTask('Order the cake', assignedTo: 'sam-hub'),
      planTask('Send invites'),
    ]);
    final dinner = (await sam.loadRecords(RecordKind.occasions)).single;
    expect(
      readPlanHistory(dinner.fields['planHistory']).single.tasks.first,
      planTask('Order the cake', done: true, assignedTo: 'sam-hub'),
    );
  });

  test('checklists saved before tasks had anyone still open', () {
    expect(readOccasionTasks('[{"title":"Send a card","done":false}]'), [
      planTask('Send a card'),
    ]);
    expect(
      writeOccasionTasks([planTask('Send a card')]),
      '[{"title":"Send a card","done":false}]',
    );
  });

  testWidgets('give an occasion’s tasks to someone, or take them', (
    tester,
  ) async {
    final database = (await tester.runAsync(() => _phone('Robin')))!;
    await tester.runAsync(
      () => database.saveRecord(RecordKind.occasions, {
        'title': 'Family dinner',
        'date': _inDays(20),
        'recurrence': 'Yearly',
        'tasks': writeOccasionTasks([
          planTask('Order the cake'),
          planTask('Send invites'),
        ]),
      }),
    );
    final id = (await tester.runAsync(
      () => database.loadRecords(RecordKind.occasions),
    ))!.single.id;
    await _openPlan(tester, database, RecordKind.occasions, occasion: id);
    expect(find.text('Anyone'), findsNWidgets(2));
    await _give(tester, 'plan-task-assignee-0', 'sam-hub');
    await _give(tester, 'plan-task-assignee-1', 'Me');
    expect(find.text('sam-hub'), findsOneWidget);
    expect(find.text('Me'), findsOneWidget);
    // Ticking it off keeps who did it.
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(
      await tester.runAsync(() => _tasks(database, RecordKind.occasions)),
      [
        planTask('Order the cake', done: true, assignedTo: 'sam-hub'),
        planTask('Send invites', assignedTo: 'Robin'),
      ],
    );
    expect(find.text('sam-hub'), findsOneWidget);
  });

  testWidgets('a member’s birthday plan can’t be shared out, others’ can', (
    tester,
  ) async {
    final database = (await tester.runAsync(() => _phone('Robin')))!;
    final soon = DateUtils.addDaysToDate(DateTime.now(), 20);
    await tester.runAsync(() async {
      for (final (name, member) in [('Sam', 'sam-hub'), ('Emma', '')]) {
        await database.saveRecord(RecordKind.people, {
          'title': name,
          'date': dateValue(DateTime(1990, soon.month, soon.day)),
          'birthdayTaskYear': '${soon.year}',
          'birthdayTasks': writeOccasionTasks([planTask('Bake a cake')]),
          if (member.isNotEmpty) memberField: member,
        });
      }
    });
    final people = (await tester.runAsync(
      () => database.loadRecords(RecordKind.people),
    ))!;
    for (final (person, chips) in [(people[0], 0), (people[1], 1)]) {
      await tester.pumpWidget(const SizedBox());
      await _openPlan(tester, database, RecordKind.people, birthday: person.id);
      expect(find.text('Bake a cake'), findsOneWidget);
      expect(find.text('Anyone'), findsNWidgets(chips));
    }
  });

  testWidgets('Life Admin steps are shared out once the item is shared', (
    tester,
  ) async {
    final database = (await tester.runAsync(() => _phone('Robin')))!;
    Future<int> save(String visibility) async {
      await database.saveRecord(RecordKind.renewals, {
        'title': 'Car insurance',
        'date': _inDays(10),
        'recurrence': 'Yearly',
        'visibility': visibility,
        'tasks': writeOccasionTasks([planTask('Get 3 quotes')]),
      });
      return (await database.loadRecords(RecordKind.renewals)).last.id;
    }

    final private = (await tester.runAsync(() => save('Private')))!;
    final shared = (await tester.runAsync(() => save('Household')))!;
    await _openPlan(tester, database, RecordKind.renewals, renewal: private);
    expect(find.text('Anyone'), findsNothing);
    expect(find.textContaining('set Visibility to Household'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _openPlan(tester, database, RecordKind.renewals, renewal: shared);
    expect(find.textContaining('set Visibility to Household'), findsNothing);
    await _give(tester, 'step-assignee-0', 'sam-hub');
    final saved = await tester.runAsync(
      () => database.loadRecords(RecordKind.renewals),
    );
    expect(
      readOccasionTasks(saved!.last.fields['tasks']).single,
      planTask('Get 3 quotes', assignedTo: 'sam-hub'),
    );
  });

  testWidgets('personal lists have nobody to give tasks to', (tester) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Family dinner',
        'date': _inDays(20),
        'recurrence': 'Yearly',
        'tasks': writeOccasionTasks([planTask('Order the cake')]),
      });
    });
    await _openPlan(tester, database, RecordKind.occasions, occasion: 1);
    expect(find.text('Order the cake'), findsOneWidget);
    expect(find.text('Anyone'), findsNothing);
  });

  testWidgets('Tasks shows who has each one', (tester) async {
    final database = (await tester.runAsync(() => _phone('Robin')))!;
    await tester.runAsync(() async {
      await database.saveRecord(RecordKind.people, {
        'title': 'Sam Patel',
        memberField: 'sam-hub',
      });
      for (final (title, who) in [
        ('Buy paint', 'sam-hub'),
        ('Book the vet', 'Robin'),
        ('Water the plants', ''),
      ]) {
        await database.saveRecord(RecordKind.tasks, {
          'title': title,
          'assignedTo': who,
        });
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OptionalListPage(
            database: database,
            list: AppList.tasks,
            onChanged: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sam Patel'), findsOneWidget);
    expect(find.byTooltip('Sam Patel is doing it'), findsOneWidget);
    expect(find.byTooltip('You’re doing it'), findsOneWidget);
    expect(find.byType(AssigneeFace), findsNWidgets(2));
  });

  testWidgets('being given checklist tasks is announced once', (tester) async {
    final calls = _notificationCalls(tester);
    await tester.runAsync(() async {
      final home = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(home.close);
      await home.initialize();
      await home.writeSetting('notifications', 'enabled');
      final phone = await _phone('Robin');
      final reminders = ReminderNotifications(
        phone,
        settingsDatabase: home,
        workspaceId: 'owner/shared-data',
      );
      Future<List<Map<Object?, Object?>>> shown() async {
        calls.clear();
        await reminders.refresh();
        return [
          for (final call in calls)
            if (call.method == 'show') call.arguments as Map<Object?, Object?>,
        ];
      }

      Future<void> save(List<OccasionTask> tasks) async {
        final record = (await phone.loadRecords(
          RecordKind.occasions,
        )).firstOrNull;
        await phone.saveRecord(RecordKind.occasions, {
          'title': 'Family dinner',
          'date': _inDays(60),
          'recurrence': 'Yearly',
          'tasks': writeOccasionTasks(tasks),
        }, id: record?.id);
      }

      const cake = 'Order the cake';
      await save([planTask(cake, assignedTo: 'sam-hub'), planTask('Invites')]);
      expect(await shown(), isEmpty);

      await save([planTask(cake, assignedTo: 'robin'), planTask('Invites')]);
      final notice = (await shown()).single;
      expect(notice['title'], '📌 New task for you');
      expect(notice['body'], allOf(contains(cake), contains('Family dinner')));
      final link = decodeReminderLink(notice['payload'] as String);
      expect(link?.kind, RecordKind.occasions);
      expect(link?.workspace, 'owner/shared-data');
      expect(await shown(), isEmpty);

      // Ticking it off and back on isn't being given it again.
      await save([planTask(cake, done: true, assignedTo: 'robin')]);
      expect(await shown(), isEmpty);
      await save([planTask(cake, assignedTo: 'robin')]);
      expect(await shown(), isEmpty);

      // Handing it to someone and back again is.
      await save([planTask(cake, assignedTo: 'sam-hub')]);
      expect(await shown(), isEmpty);
      await save([planTask(cake, assignedTo: 'robin')]);
      expect(await shown(), hasLength(1));

      // Taking one yourself isn't news.
      final id = (await phone.loadRecords(RecordKind.occasions)).single.id;
      await notePlanTaskTaken(phone, id, 'Invites');
      await save([
        planTask(cake, assignedTo: 'robin'),
        planTask('Invites', assignedTo: 'robin'),
      ]);
      expect(await shown(), isEmpty);
    });
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a task you give yourself isn’t announced, one from others is', (
    tester,
  ) async {
    final calls = _notificationCalls(tester);
    await tester.runAsync(() async {
      final home = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(home.close);
      await home.initialize();
      await home.writeSetting('notifications', 'enabled');
      final robin = await _phone('Robin');
      final sam = await _phone('sam-hub');
      final reminders = ReminderNotifications(
        robin,
        settingsDatabase: home,
        workspaceId: 'owner/shared-data',
      );
      Future<List<String>> bodies(String method) async {
        calls.clear();
        await reminders.refresh();
        return [
          for (final call in calls)
            if (call.method == method)
              '${call.arguments['title']} ${call.arguments['body']}',
        ];
      }

      Future<HouseholdRecord> task(AppDatabase phone, String title) async =>
          (await phone.loadRecords(
            RecordKind.tasks,
          )).lastWhere((task) => task.fields['title'] == title);

      // Made for yourself, whatever the capitals. Its reminders still come.
      await robin.saveRecord(RecordKind.tasks, {
        'title': 'Book the vet',
        'assignedTo': 'robin',
        'date': _inDays(5),
        'repeat': 'weekly',
      });
      expect(await bodies('show'), isEmpty);
      expect(await bodies('zonedSchedule'), contains(contains('Book the vet')));

      // Nor is it news when it comes round again after you tick it off.
      await completeTask(
        robin,
        await task(robin, 'Book the vet'),
        repeatFromDone: false,
      );
      expect(await robin.loadRecords(RecordKind.tasks), hasLength(2));
      expect(await bodies('show'), isEmpty);

      // Taking on a task that was anyone's isn't either.
      await robin.saveRecord(RecordKind.tasks, {'title': 'Buy paint'});
      final paint = await task(robin, 'Buy paint');
      await robin.saveRecord(RecordKind.tasks, {
        ...paint.fields,
        'assignedTo': 'Robin',
      }, id: paint.id);
      expect(await bodies('show'), isEmpty);

      // Someone else giving you one still is, once.
      await sam.saveRecord(RecordKind.tasks, {
        'title': 'Water the plants',
        'assignedTo': 'Robin',
      });
      await robin.applySharedHousehold(await sam.loadSharedHousehold());
      expect((await bodies('show')).single, contains('Water the plants'));
      expect(await bodies('show'), isEmpty);

      // So is getting one back that you'd handed over.
      await robin.saveRecord(RecordKind.tasks, {
        ...(await task(robin, 'Buy paint')).fields,
        'assignedTo': 'sam-hub',
      }, id: paint.id);
      expect(await bodies('show'), isEmpty);
      await sam.applySharedHousehold(await robin.loadSharedHousehold());
      final handed = await task(sam, 'Buy paint');
      await sam.saveRecord(RecordKind.tasks, {
        ...handed.fields,
        'assignedTo': 'Robin',
      }, id: handed.id);
      await robin.applySharedHousehold(await sam.loadSharedHousehold());
      expect((await bodies('show')).single, contains('Buy paint'));
    });
    debugDefaultTargetPlatformOverride = null;
  });
}
