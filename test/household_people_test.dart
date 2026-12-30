import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/occasion_gift_people.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/lists/optional_list_page.dart';
import 'package:remember_you/features/lists/task_editor.dart';
import 'package:remember_you/features/occasions/gift_idea_flow.dart';
import 'package:remember_you/features/occasions/occasion_plan_page.dart';
import 'package:remember_you/features/people/people_gifts.dart';
import 'package:remember_you/features/people/people_page.dart';

import 'support/item_sheet.dart';

Future<AppDatabase> _phone(String name) async {
  final database = AppDatabase.withExecutor(
    NativeDatabase.memory(),
    isHousehold: true,
  );
  await database.initialize();
  await database.writeSetting(householdLoginKey, name);
  await database.writeSetting(householdMembersKey, '["Robin","Alex"]');
  return database;
}

/// Everything a phone would send to the household's repository.
Future<String> _sent(AppDatabase phone) async => jsonEncode([
  for (final entry in await phone.loadSharedHousehold()) entry.toJson(),
]);

/// Both phones sync, twice so changes made while syncing get across.
Future<void> _sync(AppDatabase a, AppDatabase b) async {
  for (var round = 0; round < 2; round++) {
    await b.applySharedHousehold(await a.loadSharedHousehold());
    await a.applySharedHousehold(await b.loadSharedHousehold());
  }
}

Future<HouseholdRecord> _person(AppDatabase phone, String title) async =>
    (await phone.loadRecords(
      RecordKind.people,
    )).singleWhere((person) => person.fields['title'] == title);

void main() {
  late AppDatabase robin;
  late AppDatabase alex;

  Future<void> openPhones() async {
    robin = await _phone('Robin');
    alex = await _phone('Alex');
    addTearDown(robin.close);
    addTearDown(alex.close);
  }

  test(
    'each member becomes a person the other is reminded to buy for',
    () async {
      await openPhones();
      expect(await robin.needsMyself(), isTrue);
      await robin.saveMyself({'title': 'Robin', 'date': '1990-03-04'});
      await alex.saveMyself({'title': 'Alex', 'date': '1991-03-09'});
      expect(await robin.needsMyself(), isFalse);
      await _sync(robin, alex);

      for (final (phone, me, them) in [
        (robin, 'Robin', 'Alex'),
        (alex, 'Alex', 'Robin'),
      ]) {
        expect((await phone.loadMyself())!.fields['title'], me);
        expect(await phone.loadMemberNames(), {
          'robin': 'Robin',
          'alex': 'Alex',
        });
        expect(
          (await phone.loadPeopleToBuyFor()).map((it) => it.fields['title']),
          [them],
        );
        // Only the other person's birthday gets a gift task.
        expect(await addDueGiftTasks(phone, now: DateTime(2027, 3, 1)), 1);
        expect(
          (await phone.loadRecords(RecordKind.tasks)).single.fields['title'],
          'Arrange and buy a birthday gift for $them',
        );
      }
      // Neither task reaches the other phone.
      await _sync(robin, alex);
      expect(await robin.loadRecords(RecordKind.tasks), hasLength(1));
      expect(await alex.loadRecords(RecordKind.tasks), hasLength(1));
      expect(await _sent(robin), isNot(contains('Arrange and buy')));
      expect(await _sent(alex), isNot(contains('Arrange and buy')));
    },
  );

  test('nothing planned for a member leaves the phone', () async {
    await openPhones();
    await alex.saveMyself({'title': 'Alex', 'date': '1991-03-09'});
    await _sync(robin, alex);
    final person = await _person(robin, 'Alex');
    // Even if it's marked to share.
    await robin.saveRecord(RecordKind.gifts, {
      'title': 'Secret telescope',
      'person': 'Alex',
      'personId': '${person.id}',
      'visibility': 'Household',
    });
    await robin.saveRecord(RecordKind.tasks, {
      'title': 'Book the secret dinner',
      'person': 'Alex',
      'personId': '${person.id}',
      surpriseField: 'yes',
    });
    await robin.saveRecord(
      RecordKind.people,
      {
        ...person.fields,
        'birthdayTaskYear': '2027',
        'birthdayTasks': writeOccasionTasks([
          planTask('Order the secret cake'),
        ]),
      },
      id: person.id,
      expected: person.fields,
    );
    final gift = (await robin.loadRecords(RecordKind.gifts)).single;
    expect(gift.fields['visibility'], 'Private surprise');
    expect(await _sent(robin), isNot(contains('ecret')));

    // The plan stays put when Alex changes their own details.
    await _sync(robin, alex);
    final me = (await alex.loadMyself())!;
    await alex.saveMyself({
      'title': 'Alex',
      'date': '1991-03-09',
      'interests': 'Stars',
    }, person: me);
    await _sync(robin, alex);
    final after = await _person(robin, 'Alex');
    expect(after.fields['interests'], 'Stars');
    expect(after.fields['birthdayTasks'], contains('Order the secret cake'));
    expect(await alex.loadRecords(RecordKind.gifts), isEmpty);
    expect(await alex.loadRecords(RecordKind.tasks), isEmpty);
    expect(
      jsonEncode((await alex.loadMyself())!.fields),
      isNot(contains('ecret')),
    );
  });

  test('someone already on the list claims their place on it', () async {
    await openPhones();
    // Robin added Alex, and planned openly, before Alex joined.
    await robin.saveRecord(RecordKind.people, {
      'title': 'Alex Moss',
      'relationship': 'Partner',
      'giftOccasions': 'birthday,christmas',
      'date': '1991-03-09',
      'birthdayTaskYear': '2027',
      'birthdayTasks': writeOccasionTasks([planTask('Hire a hall')]),
    });
    final before = await _person(robin, 'Alex Moss');
    await robin.saveRecord(RecordKind.gifts, {
      'title': 'Concert tickets',
      'person': 'Alex Moss',
      'personId': '${before.id}',
      'visibility': 'Household',
    });
    expect(await addDueGiftTasks(robin, now: DateTime(2027, 3, 1)), 1);
    await _sync(robin, alex);
    // Alex's phone has all of it until they say who they are.
    expect(await alex.loadRecords(RecordKind.gifts), hasLength(1));
    expect(await alex.loadRecords(RecordKind.tasks), hasLength(1));

    await alex.saveMyself({
      'title': 'Alex',
      'date': '1991-03-09',
    }, person: await _person(alex, 'Alex Moss'));
    expect(await alex.loadRecords(RecordKind.gifts), isEmpty);
    expect(await alex.loadRecords(RecordKind.tasks), isEmpty);
    await _sync(robin, alex);

    final person = (await robin.loadRecords(RecordKind.people)).single;
    expect(person.id, before.id);
    expect(isHouseholdMember(person), isTrue);
    expect(person.fields['relationship'], 'Partner');
    // Robin loses nothing.
    expect(person.fields['birthdayTasks'], contains('Hire a hall'));
    expect(await robin.loadRecords(RecordKind.gifts), hasLength(1));
    expect(await robin.loadRecords(RecordKind.tasks), hasLength(1));
    expect(await alex.loadRecords(RecordKind.gifts), isEmpty);
    expect(await alex.loadRecords(RecordKind.tasks), isEmpty);
    // What was shared before is withdrawn, apart from the shared gift.
    final sent = await _sent(robin);
    expect(sent, isNot(contains('Hire a hall')));
    expect(sent, isNot(contains('Arrange and buy')));
    expect(
      jsonEncode((await alex.loadMyself())!.fields),
      isNot(contains('Hire')),
    );
  });

  test('an occasion never says to buy for yourself', () async {
    await openPhones();
    await robin.saveMyself({'title': 'Robin', 'date': '1990-03-04'});
    await alex.saveMyself({'title': 'Alex', 'date': '1991-03-09'});
    await robin.saveRecord(RecordKind.occasions, {
      'title': 'Christmas',
      'date': '2027-12-25',
      'recurrence': 'Yearly',
    });
    await _sync(robin, alex);
    expect(
      occasionStillToBuy(
        (await robin.loadRecords(RecordKind.occasions)).single,
        people: await robin.loadPeopleToBuyFor(),
        gifts: const [],
        tasks: const [],
      ),
      'Still to buy for Alex',
    );
  });

  test('personal mode has no members', () async {
    final personal = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(personal.close);
    await personal.initialize();
    await personal.saveRecord(RecordKind.people, {'title': 'Sam'});
    expect(await personal.needsMyself(), isFalse);
    expect(await personal.loadMyself(), isNull);
    expect(await personal.loadPeopleToBuyFor(), hasLength(1));
  });

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(key: UniqueKey(), theme: rememberYouTheme(), home: page),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Home offers to add you, and finds you on the list', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await openPhones();
      await alex.saveRecord(RecordKind.people, {
        'title': 'Alex Moss',
        'date': '1991-03-09',
      });
      await alex.saveRecord(RecordKind.people, {'title': 'Granny'});
    });
    await show(
      tester,
      HomePage(database: alex, householdRepository: 'example/data'),
    );
    await tester.tap(find.byKey(const ValueKey('home-about-you')));
    await tester.pumpAndSettle();
    // The match is picked, and their birthday filled in.
    expect(find.widgetWithText(TextField, 'Alex Moss'), findsOneWidget);
    expect(find.text('March'), findsOneWidget);
    expect(find.text('Granny'), findsNothing);
    await tester.tap(find.text('No, I’m new'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('Add the day and month of your birthday.'),
      findsOneWidget,
    );
    await tester.tap(find.bySemanticsLabel('Alex Moss'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-about-you')), findsNothing);
    final people = await alex.loadRecords(RecordKind.people);
    expect(people, hasLength(2));
    expect((await alex.loadMyself())!.id, people.first.id);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('your wishes show to the others, who can plan them quietly', (
    tester,
  ) async {
    late int me;
    late int them;
    await tester.runAsync(() async {
      await openPhones();
      me = await alex.saveMyself({'title': 'Alex', 'date': '1991-03-09'});
    });
    await show(tester, PersonPage(database: alex, personId: me));
    expect(find.text('Alex (you)'), findsOneWidget);
    expect(find.text('I buy presents for'.toUpperCase()), findsNothing);
    expect(find.byKey(const ValueKey('person-birthday-plan')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('my-wish-list')));
    await tester.pumpAndSettle();
    expect(find.byType(OptionalListPage), findsOneWidget);
    await show(
      tester,
      OptionalListPage(
        database: alex,
        list: AppList.wishes,
        addOnOpen: true,
        onChanged: () async {},
      ),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'What would you like?'),
      'Star atlas',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // Nobody had to say it should be shared.
    expect(find.text('Shared with household'), findsOneWidget);
    await show(tester, PersonPage(database: alex, personId: me));
    expect(find.text('1 wish'), findsOneWidget);
    expect(find.text('Star atlas'), findsNothing);

    await tester.runAsync(() async {
      await _sync(robin, alex);
      them = (await _person(robin, 'Alex')).id;
    });
    await show(tester, PersonPage(database: robin, personId: them));
    expect(find.text('Birthday plan, hidden from Alex'), findsOneWidget);
    await tester.tap(find.byTooltip('Add Star atlas to your gifts'));
    await tester.pumpAndSettle();
    expect(find.text('In your gifts'), findsOneWidget);
    await tester.runAsync(() async {
      final gift = (await robin.loadRecords(RecordKind.gifts)).single;
      expect(gift.fields['visibility'], 'Private surprise');
      await _sync(robin, alex);
      expect(await alex.loadRecords(RecordKind.gifts), isEmpty);
    });
  });

  testWidgets('the Wish List shows whose wish is whose, ready to plan', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await openPhones();
      await alex.saveMyself({'title': 'Alex Moss', 'date': '1991-03-09'});
      for (final (title, visibility) in [
        ('Star atlas', 'Household'),
        ('Something silly', 'Private'),
      ]) {
        await alex.saveRecord(RecordKind.wishes, {
          'title': title,
          'visibility': visibility,
          'addedBy': visibility == 'Household' ? 'Alex' : '',
        });
      }
      await _sync(robin, alex);
      // It's on in a household until someone switches it off.
      expect(await robin.readEnabledLists(), contains(AppList.wishes));
      await robin.setListEnabled(AppList.wishes, false);
      expect(await robin.readEnabledLists(), isNot(contains(AppList.wishes)));
    });
    await show(
      tester,
      OptionalListPage(
        database: robin,
        list: AppList.wishes,
        onChanged: () async {},
      ),
    );
    expect(find.text('Alex Moss’s wishes'), findsOneWidget);
    expect(find.text('Something silly'), findsNothing);
    await tester.tap(find.byTooltip('Add Star atlas to your gifts'));
    await tester.pumpAndSettle();
    expect(find.text('In your gifts'), findsOneWidget);
    await tester.runAsync(() async {
      final gift = (await robin.loadRecords(RecordKind.gifts)).single;
      expect(gift.fields['visibility'], 'Private surprise');
      expect(gift.fields['person'], 'Alex Moss');
    });
  });

  testWidgets('an occasion points to the Wish List of who’s left to buy for', (
    tester,
  ) async {
    late int christmas;
    late int them;
    await tester.runAsync(() async {
      await openPhones();
      await alex.saveMyself({'title': 'Alex Moss', 'date': '1991-03-09'});
      for (final title in ['Star atlas', 'Coffee grinder', 'Socks']) {
        await alex.saveRecord(RecordKind.wishes, {
          'title': title,
          'visibility': 'Household',
          'addedBy': 'Alex',
        });
      }
      final date = DateTime.now().add(const Duration(days: 30));
      await robin.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'date': date.toIso8601String().substring(0, 10),
        'recurrence': 'Yearly',
      });
      await _sync(robin, alex);
      christmas = (await robin.loadRecords(RecordKind.occasions)).single.id;
      them = (await _person(robin, 'Alex Moss')).id;
      // An idea that isn't for anything yet goes on the plan, not a copy.
      await robin.planWish(
        await _person(robin, 'Alex Moss'),
        (await robin.loadRecords(
          RecordKind.wishes,
        )).firstWhere((wish) => wish.fields['title'] == 'Socks'),
      );
    });
    Widget plan(AppDatabase phone, int id) => OccasionPlanPage(
      database: phone,
      occasionId: id,
      onEdit: (_) async {},
      onDelete: (_) async {},
      onAddGift: (_, _) async {},
    );
    final box = find.text('Check out Alex’s Wish List');
    await show(tester, plan(robin, christmas));
    // Which come first depends on the order they synced in.
    expect(find.textContaining('and 1 more'), findsOneWidget);
    await tester.tap(box);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add Socks to your gifts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add Star atlas to your gifts'));
    await tester.pumpAndSettle();
    expect(find.text('In your gifts'), findsNWidgets(2));
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    // They're only ideas so far, so the box stays until one is bought.
    expect(box, findsOneWidget);
    await tester.tap(tickBox('Socks'));
    await tester.pumpAndSettle();
    expect(box, findsNothing);
    // The open plan would reload on the test's clock and block the sync.
    await show(tester, const SizedBox());
    await tester.runAsync(() async {
      final gifts = await robin.loadRecords(RecordKind.gifts);
      expect(gifts, hasLength(2));
      for (final gift in gifts) {
        expect(gift.fields['occasionId'], '$christmas');
        expect(gift.fields['visibility'], 'Private surprise');
      }
      await _sync(robin, alex);
      expect(await alex.loadRecords(RecordKind.gifts), isEmpty);
    });

    // Their birthday has it too, but never their own phone.
    await show(tester, birthdayPlanPage(database: robin, personId: them));
    expect(box, findsOneWidget);
    late int theirs;
    await tester.runAsync(() async {
      theirs = (await alex.loadRecords(RecordKind.occasions)).single.id;
    });
    await show(tester, plan(alex, theirs));
    expect(box, findsNothing);
  });

  testWidgets('a gift for a member can’t be shared by mistake', (tester) async {
    await show(
      tester,
      const GiftIdeaFlow(
        people: [],
        occasions: [],
        household: true,
        occasionLabel: 'Birthday',
        recipient: (id: 1, fields: {'title': 'Alex', memberField: 'Alex'}),
      ),
    );
    expect(find.textContaining('Alex won’t see it'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNothing);
  });

  testWidgets('a task about a member starts out hidden from them', (
    tester,
  ) async {
    late HouseholdRecord person;
    await tester.runAsync(() async {
      await openPhones();
      await alex.saveMyself({'title': 'Alex', 'date': '1991-03-09'});
      await _sync(robin, alex);
      person = await _person(robin, 'Alex');
    });
    await show(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => editTask(context, robin, personId: person.id),
          child: const Text('Open'),
        ),
      ),
    );
    Future<void> add(String title, {bool share = false}) async {
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, title);
      expect(find.text('Keep it from Alex'), findsOneWidget);
      if (share) await tester.tap(find.byKey(const ValueKey('task-surprise')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save task'));
      await tester.pumpAndSettle();
    }

    await add('Book a table');
    await add('Collect the prescription', share: true);
    await tester.runAsync(() async {
      await _sync(robin, alex);
      expect(await robin.loadRecords(RecordKind.tasks), hasLength(2));
      expect(
        (await alex.loadRecords(RecordKind.tasks)).single.fields['title'],
        'Collect the prescription',
      );
    });
  });
}
