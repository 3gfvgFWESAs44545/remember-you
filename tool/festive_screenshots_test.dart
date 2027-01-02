// Renders the festive Next up cards, plans and pictures to PNGs, to check them
// after changing a drawing. Not part of the test suite: run with
//   flutter test --update-goldens tool/festive_screenshots_test.dart
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/app/app_look.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/palette.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/occasions/occasion_plan_page.dart';
import 'package:remember_you/features/occasions/planning_page.dart';
import 'package:remember_you/features/people/people_page.dart';
import 'package:remember_you/features/settings/more_page.dart';
import 'package:remember_you/features/shopping/aisle_editor_page.dart';
import 'package:remember_you/features/shopping/shopping_aisles.dart';
import 'package:remember_you/features/shopping/shopping_page.dart';
import 'package:remember_you/features/shopping/shopping_settings_page.dart';

final _today = DateUtils.dateOnly(DateTime.now());

/// Each title, and the age for a birthday.
const _cards = <(String, String, int?)>[
  ('new-year', 'New Year’s Day', null),
  ('valentines', 'Valentine’s Day', null),
  ('st-patricks', 'St Patrick’s Day', null),
  ('mothers-day', 'Mother’s Day', null),
  ('easter', 'Easter', null),
  ('fathers-day', 'Father’s Day', null),
  ('halloween', 'Halloween', null),
  ('bonfire-night', 'Bonfire Night', null),
  ('thanksgiving', 'Thanksgiving', null),
  ('christmas', 'Christmas', null),
  ('boxing-day', 'Boxing Day', null),
  ('anniversary', 'Our anniversary', null),
  ('birthday', 'Emma', 34),
  ('birthday-60', 'Dad', 60),
  ('birthday-100', 'Nan', 100),
  ('birthday-1', 'Isla', 1),
  ('birthday-long', 'Alexandra Featherstone', 21),
  ('other', 'Summer party', null),
];

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
    );
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT']!;
    await _font(appFont, [
      for (final weight in [400, 500, 600, 700, 800])
        'assets/fonts/PlusJakartaSans-$weight.ttf',
    ]);
    await _font('MaterialIcons', [
      '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
  });

  Future<void> shoot(
    WidgetTester tester,
    String name,
    String title, {
    int? age,
    required bool dark,
    bool black = false,
    int days = 5,
    Size size = const Size(390, 420),
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    final due = DateUtils.addDaysToDate(_today, days);
    final tasks = days == 0
        ? <String, String>{}
        : {
            'tasks':
                '[{"title":"Send cards","done":true},{"title":"Order the food","done":false}]',
          };
    await tester.runAsync(() async {
      await database.initialize();
      if (age != null) {
        await database.saveRecord(RecordKind.people, {
          'title': title,
          'date': dateValue(DateTime(due.year - age, due.month, due.day)),
        });
      } else {
        await database.saveRecord(RecordKind.occasions, {
          'title': title,
          'date': dateValue(due),
          'recurrence': 'Yearly',
          ...tasks,
        });
      }
    });
    palette = buildPalette(
      dark: dark,
      black: black,
      accent: AccentColour.washi,
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: rememberYouThemeFor(palette),
        home: HomePage(database: database),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../build/festive/$name.png'),
    );
    await tester.pumpWidget(const SizedBox());
  }

  for (final (name, title, age) in _cards) {
    testWidgets(name, (tester) async {
      for (final dark in [true, false]) {
        final shade = dark ? 'dark' : 'light';
        await shoot(tester, '$shade-$name', title, age: age, dark: dark);
        await shoot(
          tester,
          '$shade-$name-today',
          title,
          age: age,
          dark: dark,
          days: 0,
        );
      }
    });
  }

  testWidgets('other sizes', (tester) async {
    const tablet = Size(800, 420);
    for (final title in ['Christmas', 'Easter']) {
      final key = title.toLowerCase();
      await shoot(tester, 'tablet-$key', title, dark: true, size: tablet);
      await shoot(tester, 'home-$key', title, dark: true);
      await shoot(tester, 'black-$key', title, dark: true, black: true);
    }
  });

  /// Saves a picture of any page, with [seed] adding what it shows.
  Future<void> page(
    WidgetTester tester,
    String name,
    Future<void> Function(AppDatabase) seed,
    Widget Function(AppDatabase) build, {
    bool dark = true,
    Size size = const Size(390, 844),
    double text = 1,
    bool household = false,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final database = AppDatabase.withExecutor(
      NativeDatabase.memory(),
      isHousehold: household,
    );
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await seed(database);
    });
    palette = buildPalette(dark: dark, accent: AccentColour.washi);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: rememberYouThemeFor(palette),
        home: build(database),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../build/festive/$name.png'),
    );
    await tester.pumpWidget(const SizedBox());
  }

  String tasks(bool done) =>
      '[{"title":"Send cards","done":true},{"title":"Order the food","done":$done}]';
  String inDays(int days) => dateValue(DateUtils.addDaysToDate(_today, days));
  Map<String, String> person(String name, int age, int days) {
    final due = DateUtils.addDaysToDate(_today, days);
    return {
      'title': name,
      'date': dateValue(DateTime(due.year - age, due.month, due.day)),
    };
  }

  Future<void> planPage(
    WidgetTester tester,
    String name,
    String title, {
    int? age,
    bool done = false,
    bool dark = true,
    Size size = const Size(390, 640),
    double text = 1,
  }) => page(
    tester,
    name,
    (database) async {
      if (age != null) {
        final due = DateUtils.addDaysToDate(_today, 20);
        await database.saveRecord(RecordKind.people, {
          ...person(title, age, 20),
          'birthdayTaskYear': '${due.year}',
          'birthdayTasks': tasks(done),
        });
      } else {
        await database.saveRecord(RecordKind.occasions, {
          'title': title,
          'date': inDays(20),
          'recurrence': 'Yearly',
          'tasks': tasks(done),
        });
        final id = (await database.loadRecords(RecordKind.occasions)).single.id;
        for (final gift in ['Pottery tools', 'Cosy slippers', 'Board game']) {
          await database.saveRecord(RecordKind.gifts, {
            'title': gift,
            'occasionId': '$id',
            'status': done || gift == 'Pottery tools' ? 'Bought' : 'To buy',
          });
        }
      }
    },
    (database) => age != null
        ? OccasionPlanPage.birthday(
            database: database,
            personId: 1,
            onOpenPerson: (_) async {},
            onAddGift: (_, _) async {},
            onEditGift: (_) async {},
          )
        : OccasionPlanPage(
            database: database,
            occasionId: 1,
            onEdit: (_) async {},
            onDelete: (_) async {},
            onAddGift: (_, _) async {},
            onEditGift: (_) async {},
          ),
    dark: dark,
    size: size,
    text: text,
  );

  for (final (name, title, age) in _cards) {
    testWidgets('plan $name', (tester) async {
      for (final dark in [true, false]) {
        for (final done in [false, true]) {
          await planPage(
            tester,
            '${dark ? 'dark' : 'light'}-plan-$name${done ? '-done' : ''}',
            title,
            age: age,
            done: done,
            dark: dark,
            size: Size(390, name == 'christmas' ? 844 : 290),
          );
        }
      }
    });
  }

  testWidgets('plans in other sizes', (tester) async {
    for (final title in ['Christmas', 'Easter', 'Mother’s Day']) {
      final key = title.split(RegExp('[^A-Za-z]')).first.toLowerCase();
      await planPage(
        tester,
        'tablet-plan-$key',
        title,
        size: const Size(800, 420),
      );
      await planPage(
        tester,
        'small-plan-$key',
        title,
        size: const Size(330, 420),
      );
      await planPage(tester, 'large-text-plan-$key', title, text: 1.6);
    }
  });

  testWidgets('other places', (tester) async {
    for (final dark in [true, false]) {
      final shade = dark ? 'dark' : 'light';
      Future<void> occasions(AppDatabase database) async {
        for (final (index, title) in const [
          'New Year’s Day',
          'Valentine’s Day',
          'Mother’s Day',
          'St Patrick’s Day',
          'Easter',
          'Father’s Day',
          'Halloween',
        ].indexed) {
          await database.saveRecord(RecordKind.occasions, {
            'title': title,
            'date': inDays(5 + index * 20),
            'recurrence': 'Yearly',
            if (index.isEven) 'tasks': tasks(false),
          });
        }
        await database.saveRecord(RecordKind.people, person('Emma', 34, 30));
      }

      await page(
        tester,
        '$shade-occasions',
        occasions,
        (database) => PlanningPage(
          database: database,
          kind: RecordKind.occasions,
          title: 'Occasions',
          icon: Icons.event,
          tint: Colors.green,
        ),
        dark: dark,
      );
      await page(
        tester,
        '$shade-coming-up',
        occasions,
        (database) => HomePage(database: database),
        dark: dark,
      );
      for (final (name, title, age, days) in const [
        ('60', 'Paul', 60, 5),
        ('34', 'Emma', 34, 0),
        ('100', 'Nan', 100, 1),
      ]) {
        await page(
          tester,
          '$shade-person-$name',
          (database) => database.saveRecord(RecordKind.people, {
            ...person(title, age, days),
            'relationship': 'Family',
            'interests': 'Vinyl, walking',
          }),
          (database) => PersonPage(database: database, personId: 1),
          dark: dark,
        );
      }
      Future<void> nothing(AppDatabase _) async {}
      await page(
        tester,
        '$shade-empty-home',
        nothing,
        (database) => HomePage(database: database),
        dark: dark,
        size: const Size(390, 500),
      );
      await page(
        tester,
        '$shade-empty-people',
        nothing,
        (database) => PeoplePage(database: database),
        dark: dark,
        size: const Size(390, 500),
      );
      await page(
        tester,
        '$shade-empty-shopping',
        nothing,
        (database) => ShoppingPage(database: database),
        dark: dark,
        size: const Size(390, 500),
      );
      await page(
        tester,
        '$shade-done-shopping',
        (database) async {
          await database.addItem('Milk', 'Dairy', '', '');
          final item = (await database.loadItems()).single;
          await database.setChecked(item.id, true);
        },
        (database) => ShoppingPage(database: database),
        dark: dark,
        size: const Size(390, 500),
      );
    }
  });

  testWidgets('painted icons', (tester) async {
    Future<void> shopping(AppDatabase database) async {
      await database.writeSetting(
        'shoppingAisles',
        '[{"name":"Frozen"},{"name":"Dog food"},'
            '{"name":"Barbecue and garden party","icon":"bbq","colour":"plum"},'
            '{"name":"Bakery"},{"name":"Treats & Snacks"},{"name":"Drinks"}]',
      );
      for (final (item, aisle) in const [
        ('Peas', 'Frozen'),
        ('Chew sticks', 'Dog food'),
        ('Charcoal', 'Barbecue and garden party'),
        ('Bread', 'Bakery'),
        ('Crisps', 'Treats & Snacks'),
        ('Squash', 'Drinks'),
      ]) {
        await database.addItem(item, aisle, '', '');
      }
    }

    const small = Size(330, 700);
    for (final (name, dark, size, text) in const [
      ('dark', true, Size(390, 844), 1.0),
      ('light', false, Size(390, 844), 1.0),
      ('small', true, small, 1.0),
      ('large-text', false, Size(390, 844), 1.6),
    ]) {
      Future<void> shot(
        String what,
        Future<void> Function(AppDatabase) seed,
        Widget Function(AppDatabase) build, {
        bool household = false,
      }) => page(
        tester,
        '$name-$what',
        seed,
        build,
        dark: dark,
        size: size,
        text: text,
        household: household,
      );
      await shot(
        'aisles',
        shopping,
        (database) => ShoppingPage(database: database),
      );
      await shot(
        'aisle-settings',
        shopping,
        (database) => ShoppingSettingsPage(database: database),
      );
      for (final (what, aisle) in const [
        ('new-aisle', null),
        (
          'edit-aisle',
          (
            name: 'Dog food',
            hidden: false,
            icon: null,
            colour: AisleColour.purple,
          ),
        ),
      ]) {
        await shot(
          what,
          (_) async {},
          (_) => AisleEditorPage(aisles: const [], aisle: aisle),
        );
      }
      await shot(
        'more',
        shopping,
        (database) => ListsPage(
          database: database,
          openList: (_) async {},
          openListSettings: (_) {},
          editDock: () async {},
          openGifts: () async {},
          openSettings: () async {},
          offTheBar: () => [
            (
              label: 'Occasions',
              art: 'section-occasions',
              line: 'Dates to plan for',
              open: () async {},
            ),
          ],
        ),
      );
      for (final (age, days) in const [(40, 31), (34, 100)]) {
        await shot(
          'your-page-$age',
          (database) async {
            await database.writeSetting(householdLoginKey, 'alex');
            await database.saveMyself({
              ...person('Alex', age, days),
              'interests': 'Vinyl, walking',
            });
            await database.saveRecord(RecordKind.occasions, {
              'title': 'Graduation',
              'date': inDays(60),
              'personId': '1',
              'milestone': 'yes',
              'recurrence': 'Yearly',
            });
          },
          (database) => PersonPage(database: database, personId: 1),
          household: true,
        );
      }
    }
  });
}
