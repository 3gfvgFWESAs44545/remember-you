import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/festive_art.dart';
import 'package:remember_you/app/festive_cards.dart';
import 'package:remember_you/app/painted_tile.dart';
import 'package:remember_you/app/ry_icons.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/occasions/occasion_plan_page.dart';
import 'package:remember_you/features/occasions/planning_page.dart';
import 'package:remember_you/features/people/birthday_settings_page.dart';
import 'package:remember_you/features/people/people_page.dart';
import 'package:remember_you/features/shopping/shopping_page.dart';

import 'support/item_sheet.dart';

final today = DateUtils.dateOnly(DateTime.now());

String inDays(int days) => dateValue(DateUtils.addDaysToDate(today, days));

/// Someone who reaches [age] in [days] days.
Map<String, String> person(String name, int age, int days) {
  final due = DateUtils.addDaysToDate(today, days);
  return {
    'title': name,
    'date': dateValue(DateTime(due.year - age, due.month, due.day)),
  };
}

const allDone =
    '[{"title":"Send cards","done":true},{"title":"Order the food","done":true}]';
const halfDone =
    '[{"title":"Send cards","done":true},{"title":"Order the food","done":false}]';

Finder picture(String name) => find.byWidgetPredicate(
  (widget) => widget is FestivePicture && widget.name.startsWith(name),
);

Future<AppDatabase> start(
  WidgetTester tester,
  Future<void> Function(AppDatabase) seed, {
  bool household = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 1400);
  addTearDown(tester.view.reset);
  final database = AppDatabase.withExecutor(
    NativeDatabase.memory(),
    isHousehold: household,
  );
  addTearDown(database.close);
  addTearDown(() => festiveCards.value = true);
  await tester.runAsync(() async {
    await database.initialize();
    await seed(database);
  });
  return database;
}

Future<void> show(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.pumpAndSettle();
}

Widget plan(AppDatabase database, [int id = 1]) => OccasionPlanPage(
  database: database,
  occasionId: id,
  onEdit: (_) async {},
  onDelete: (_) async {},
  onAddGift: (_, _) async {},
);

Widget birthdayPlan(AppDatabase database, int id) => OccasionPlanPage.birthday(
  database: database,
  personId: id,
  onOpenPerson: (_) async {},
  onAddGift: (_, _) async {},
);

Future<int> save(
  AppDatabase database,
  RecordKind kind,
  Map<String, String> fields,
) async {
  await database.saveRecord(kind, fields);
  return (await database.loadRecords(kind)).last.id;
}

void main() {
  setUpAll(() async {
    final font = FontLoader(appFont);
    for (final weight in [400, 500, 600, 700, 800]) {
      final file = File('assets/fonts/PlusJakartaSans-$weight.ttf');
      font.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
    await font.load();
  });

  FestiveDecoration decoration(WidgetTester tester) =>
      tester.widget(find.byType(FestiveDecoration));

  testWidgets('a plan is dressed for its occasion', (tester) async {
    late int id;
    final database = await start(tester, (database) async {
      id = await save(database, RecordKind.occasions, {
        'title': 'Christmas',
        'date': inDays(20),
        'recurrence': 'Yearly',
        'tasks': halfDone,
      });
    });
    await show(tester, plan(database, id));
    expect(decoration(tester).look.decoration, 'christmas');
    expect(decoration(tester).crowded, isFalse);
    expect(find.byType(CandyStripes), findsOneWidget);
    expect(find.text('1 thing left to do'), findsOneWidget);
    expect(picture('finished'), findsNothing);

    festiveCards.value = false;
    await tester.pumpAndSettle();
    expect(find.byType(FeatureBanner), findsOneWidget);
    expect(find.byType(FestiveDecoration), findsNothing);
    expect(find.byType(FestiveIconTile), findsNothing);
  });

  testWidgets('finishing a plan celebrates and wraps the gifts', (
    tester,
  ) async {
    late int id;
    final database = await start(tester, (database) async {
      id = await save(database, RecordKind.occasions, {
        'title': 'Christmas',
        'date': inDays(20),
        'recurrence': 'Yearly',
        'tasks': allDone,
      });
      await database.saveRecord(RecordKind.gifts, {
        'title': 'Board game',
        'occasionId': '$id',
        'status': 'To buy',
      });
    });
    await show(tester, plan(database, id));
    expect(picture('finished'), findsNothing);
    expect(picture('present-'), findsNothing);

    // Buying the last gift finishes the plan.
    await tester.tap(tickBox('Board game'));
    await tester.pumpAndSettle();
    expect(find.text('Everything’s ready. Nice work!'), findsOneWidget);
    expect(picture('finished'), findsOneWidget);
    expect(picture('present-'), findsOneWidget);
    final present = find.byWidgetPredicate(
      (widget) => '${widget.key}'.contains('wrapped-gift-'),
    );
    expect(
      tester.getSemantics(present),
      isSemantics(label: 'Board game', hasCheckedState: true, isChecked: true),
    );

    // A wrapped gift can still be unticked.
    await tester.tap(present);
    await tester.pumpAndSettle();
    expect(picture('finished'), findsNothing);
    expect(find.text('1 thing left to do'), findsOneWidget);
  });

  testWidgets('a big birthday plan has its number, unless ages are hidden', (
    tester,
  ) async {
    late int id;
    final database = await start(tester, (database) async {
      id = await save(database, RecordKind.people, person('Emma', 60, 20));
    });
    await show(tester, birthdayPlan(database, id));
    expect(find.text('Emma turns 60'), findsOneWidget);
    expect(decoration(tester).look.number, 60);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => database.writeSetting(birthdaysShowAgeKey, 'no'),
    );
    await show(tester, birthdayPlan(database, id));
    expect(find.textContaining('60'), findsNothing);
    expect(find.text('Emma\'s birthday'), findsOneWidget);
    expect(decoration(tester).look.number, isNull);
  });

  testWidgets('the drawing moves down below a long title', (tester) async {
    late int id;
    final database = await start(tester, (database) async {
      id = await save(
        database,
        RecordKind.people,
        person('Alexandra Featherstone', 34, 20),
      );
    });
    await show(tester, birthdayPlan(database, id));
    expect(decoration(tester).drop, greaterThan(30));
    expect(decoration(tester).crowded, isFalse);
  });

  testWidgets('remembering someone stays plain', (tester) async {
    late int id;
    final database = await start(tester, (database) async {
      id = await save(database, RecordKind.occasions, {
        'title': 'Grandad',
        'milestone': 'yes',
        'tone': 'gentle',
        'date': inDays(20),
        'recurrence': 'Yearly',
        'tasks': allDone,
      });
    });
    await show(tester, plan(database, id));
    expect(find.byType(FeatureBanner), findsOneWidget);
    expect(find.byType(FestiveDecoration), findsNothing);
    expect(find.byType(FestivePicture), findsNothing);
    expect(find.byType(PaintedTile), findsNothing);
  });

  testWidgets('Occasions shows painted icons, and follows the switch', (
    tester,
  ) async {
    final database = await start(tester, (database) async {
      for (final title in ['Christmas', 'Easter']) {
        await database.saveRecord(RecordKind.occasions, {
          'title': title,
          'date': inDays(20),
          'recurrence': 'Yearly',
          'tasks': halfDone,
        });
      }
    });
    await show(
      tester,
      PlanningPage(
        database: database,
        kind: RecordKind.occasions,
        title: 'Occasions',
        icon: Icons.event,
        tint: Colors.green,
      ),
    );
    expect(
      {
        for (final icon in tester.widgetList<FestiveIconTile>(
          find.byType(FestiveIconTile),
        ))
          icon.name,
      },
      {'christmas', 'easter'},
    );
    festiveCards.value = false;
    await tester.pumpAndSettle();
    expect(find.byType(FestiveIconTile), findsNothing);
    expect(find.byType(RyIconTile), findsWidgets);
  });

  testWidgets('birthday week dresses up their page', (tester) async {
    late int soon, later;
    final database = await start(tester, (database) async {
      soon = await save(database, RecordKind.people, person('Emma', 60, 5));
      later = await save(database, RecordKind.people, person('Milo', 40, 12));
    });
    await show(tester, PersonPage(database: database, personId: soon));
    expect(picture('party-hat'), findsOneWidget);
    expect(find.byType(FestiveBirthdayCard), findsOneWidget);
    expect(find.text('In 5 days'), findsOneWidget);
    expect(decoration(tester).look.number, 60);
    await tester.tap(find.byKey(const ValueKey('person-birthday-plan')));
    await tester.pumpAndSettle();
    expect(find.text('Birthday plan'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await show(tester, PersonPage(database: database, personId: later));
    expect(picture('party-hat'), findsNothing);
    expect(find.byType(FestiveBirthdayCard), findsNothing);
    expect(find.byKey(const ValueKey('person-birthday-plan')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    festiveCards.value = false;
    await show(tester, PersonPage(database: database, personId: soon));
    expect(picture('party-hat'), findsNothing);
    expect(find.byType(FestiveBirthdayCard), findsNothing);
  });

  testWidgets('your own page has a birthday card and No spoilers', (
    tester,
  ) async {
    late int me;
    final database = await start(tester, (database) async {
      await database.writeSetting(householdLoginKey, 'alex');
      me = await database.saveMyself(person('Alex', 40, 31));
    }, household: true);
    final birthday = find.byKey(const ValueKey('my-birthday'));
    await show(tester, PersonPage(database: database, personId: me));
    expect(tester.widget(birthday), isA<FestiveBirthdayCard>());
    expect(find.textContaining('Turns 40\non '), findsOneWidget);
    expect(decoration(tester).look.number, 40);
    expect(find.text('No spoilers'), findsOneWidget);
    expect(picture('no-spoilers'), findsOneWidget);

    // The everyday icons stay painted when Festive cards is off.
    await tester.pumpWidget(const SizedBox());
    festiveCards.value = false;
    await show(tester, PersonPage(database: database, personId: me));
    expect(tester.widget(birthday), isA<ListTile>());
    expect(find.byType(FestiveDecoration), findsNothing);
    expect({
      for (final tile in tester.widgetList<PaintedTile>(
        find.byType(PaintedTile),
      ))
        tile.name,
    }, containsAll(['interests', 'wish', 'milestone']));
  });

  testWidgets('a gift’s icon shows how far along it is', (tester) async {
    final database = await start(tester, (database) async {
      for (final status in ['Idea', 'To buy', 'Bought']) {
        await save(database, RecordKind.gifts, {
          'title': 'Gift $status',
          'status': status,
        });
      }
    });
    await show(
      tester,
      PlanningPage(
        database: database,
        kind: RecordKind.gifts,
        title: 'Gift ideas',
        icon: Icons.card_giftcard,
        tint: Colors.purple,
      ),
    );
    await tester.tap(find.text('Bought (1)'));
    await tester.pumpAndSettle();
    for (final (status, icon) in [
      ('Idea', 'gift-idea'),
      ('To buy', 'gift-to-buy'),
      ('Bought', 'present-'),
    ]) {
      final row = find.ancestor(
        of: find.text('Gift $status'),
        matching: find.byType(ListTile),
      );
      expect(
        tester
            .widget<PaintedTile>(
              find.descendant(of: row, matching: find.byType(PaintedTile)),
            )
            .name,
        startsWith(icon),
      );
      expect(
        find.descendant(of: row, matching: find.text(status)),
        findsOneWidget,
      );
    }
  });

  testWidgets('empty screens have a picture', (tester) async {
    final database = await start(tester, (_) async {});
    await show(tester, HomePage(database: database));
    expect(picture('nothing-coming-up'), findsOneWidget);
    festiveCards.value = false;
    await tester.pumpAndSettle();
    expect(picture('nothing-coming-up'), findsNothing);
    expect(find.text('Nothing coming up yet'), findsOneWidget);
    festiveCards.value = true;

    await tester.pumpWidget(const SizedBox());
    await show(tester, PeoplePage(database: database));
    expect(picture('people'), findsOneWidget);
    expect(find.text('No one here yet'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await show(tester, ShoppingPage(database: database));
    expect(picture('shopping-empty'), findsOneWidget);
  });

  testWidgets('large text never overflows', (tester) async {
    late int id;
    final database = await start(tester, (database) async {
      id = await save(
        database,
        RecordKind.people,
        person('Alexandra Featherstone', 60, 5),
      );
    });
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(320, 1400);
    await show(tester, birthdayPlan(database, id));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await show(tester, PersonPage(database: database, personId: id));
    expect(tester.takeException(), isNull);
  });
}
