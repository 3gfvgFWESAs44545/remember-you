import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/features/life_admin/life_admin_steps.dart';
import 'package:remember_you/features/lists/optional_list_page.dart';
import 'package:remember_you/features/occasions/planning_page.dart';
import 'package:remember_you/features/people/people_gifts.dart';
import 'package:remember_you/features/recommendations/recommendations_page.dart';
import 'package:remember_you/features/shopping/shopping_page.dart';
import 'package:remember_you/features/shopping/usuals.dart';

import 'support/item_sheet.dart';

void main() {
  Future<AppDatabase> open(
    WidgetTester tester,
    Widget Function(AppDatabase database) page,
    Future<void> Function(AppDatabase database) fill,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 900);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await fill(database);
    });
    await tester.pumpWidget(MaterialApp(home: page(database)));
    await tester.pumpAndSettle();
    return database;
  }

  Widget list(AppDatabase database, AppList list) =>
      OptionalListPage(database: database, list: list, onChanged: () async {});

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(FilledButton, label);

  testWidgets('tapping a shopping item opens it, and only its box ticks it', (
    tester,
  ) async {
    final database = await open(
      tester,
      (database) => ShoppingPage(database: database),
      (database) => database.addItem('Milk', 'Dairy', '2', 'Semi-skimmed'),
    );
    Future<ShoppingItem?> milk() async =>
        (await database.loadItems()).firstOrNull;
    expect(find.byTooltip('Edit Milk'), findsNothing);
    await tap(tester, find.text('Milk × 2'));
    expect((await milk())!.checked, isFalse);
    expect(find.text('Semi-skimmed'), findsWidgets);
    expect(find.byTooltip('Edit Milk'), findsOneWidget);

    // The big button ticks it off, and puts it back.
    await tap(tester, button('Tick off'));
    expect((await milk())!.checked, isTrue);
    await tap(tester, find.text('Collected (1)'));
    await tap(tester, find.widgetWithText(ListTile, 'Milk'));
    await tap(tester, button('Put it back on the list'));
    expect((await milk())!.checked, isFalse);

    await tap(tester, find.text('Milk × 2'));
    await pickOption(tester, 'Milk', 'Add to my usuals');
    expect(await loadUsuals(database), {'milk'});

    // It can go straight from the list, once it's asked.
    await tap(tester, find.text('Milk × 2'));
    await pickOption(tester, 'Milk', 'Delete');
    await tap(tester, find.text('Keep it'));
    expect(await milk(), isNotNull);
    await tap(tester, find.text('Milk × 2'));
    await pickOption(tester, 'Milk', 'Delete');
    await tap(tester, button('Delete'));
    expect(await milk(), isNull);
    expect(await loadUsuals(database), isEmpty);
  });

  testWidgets('a task opens in a panel with a pencil, ⋯ and Tick off', (
    tester,
  ) async {
    final database = await open(
      tester,
      (database) => list(database, AppList.tasks),
      (database) async {
        await database.saveRecord(RecordKind.tasks, {
          'title': 'Water the plants',
          'date': dateValue(DateTime.now()),
          'repeat': 'daily',
          'notes': 'Not the cactus',
        });
      },
    );
    Future<List<HouseholdRecord>> tasks() =>
        database.loadRecords(RecordKind.tasks);
    await tap(tester, find.text('Water the plants'));
    expect(find.text('Not the cactus'), findsOneWidget);
    await tap(tester, find.byTooltip('Edit Water the plants'));
    expect(find.text('Edit task'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Water the herbs');
    // A tap outside doesn't lose what's typed.
    await tester.tapAt(const Offset(200, 5));
    await tester.pumpAndSettle();
    await tap(tester, button('Save changes'));
    expect((await tasks()).single.fields['title'], 'Water the herbs');

    // Ticked off from its panel, it still comes back tomorrow.
    await tap(tester, find.text('Water the herbs'));
    await tap(tester, button('Tick off'));
    expect(
      [for (final task in await tasks()) task.fields['complete']],
      ['yes', 'no'],
    );
  });

  testWidgets('deleting an automatic gift task keeps it from coming back', (
    tester,
  ) async {
    final database = await open(
      tester,
      (database) => list(database, AppList.tasks),
      (database) async {
        // Its occasion isn't saved, so the group opens in place.
        await database.saveRecord(RecordKind.tasks, {
          'title': 'Arrange and buy an Easter gift for Emma',
          'person': 'Emma',
          'personId': '4',
          'occasion': 'Easter',
          'autoGift': '4:easter:2030-04-21',
        });
      },
    );
    await tap(tester, find.text('Easter gifts'));
    await openAndPick(
      tester,
      'Arrange and buy an Easter gift for Emma',
      'Delete',
    );
    expect(find.textContaining('won’t be added again'), findsOneWidget);
    await tap(tester, button('Delete'));
    expect(await database.loadRecords(RecordKind.tasks), isEmpty);
    expect(
      await database.readSetting('peopleSkippedGiftTasks'),
      contains('4:easter:2030-04-21'),
    );
    expect(await addDueGiftTasks(database), 0);
  });

  testWidgets('a wish and a recommendation open the same way', (tester) async {
    await open(tester, (database) => list(database, AppList.wishes), (
      database,
    ) async {
      await database.saveRecord(RecordKind.wishes, {
        'title': 'Walking boots',
        'link': 'https://example.com/boots',
      });
      await database.saveRecord(RecordKind.wishes, {'title': 'Socks'});
    });
    await tap(tester, find.text('Walking boots'));
    expect(button('Open the link'), findsOneWidget);
    await tap(tester, find.byTooltip('Options for Walking boots'));
    // The pencil edits, so ⋯ doesn't offer it again.
    expect(find.widgetWithText(ListTile, 'Edit'), findsNothing);
    for (final option in ['Copy wish', 'Delete']) {
      expect(find.widgetWithText(ListTile, option), findsOneWidget);
    }
    // Back closes the menu, then the panel, and leaves the page.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Copy wish'), findsNothing);
    expect(button('Open the link'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(button('Open the link'), findsNothing);
    await tap(tester, find.text('Socks'));
    expect(button('Copy wish'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final database = await open(
      tester,
      (database) => RecommendationsPage(database: database),
      (database) => database.saveRecord(RecordKind.recommendations, {
        'title': 'Tunic',
        'category': 'game',
        'recommendedBy': 'Avery',
      }),
    );
    await tap(tester, find.text('Tunic'));
    await tap(tester, find.byTooltip('Options for Tunic'));
    expect(find.text('Copy a thank-you'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Edit Tunic').hitTestable());
    expect(find.text('Edit recommendation'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    await tap(tester, find.text('Tunic'));
    await tap(tester, button('Tick off'));
    expect(
      (await database.loadRecords(
        RecordKind.recommendations,
      )).single.fields['finished'],
      'yes',
    );
  });

  testWidgets('buying a gift from Gift ideas ticks off its task', (
    tester,
  ) async {
    final date = DateUtils.addDaysToDate(DateTime.now(), 20);
    final database = await open(
      tester,
      (database) => PlanningPage(
        database: database,
        kind: RecordKind.gifts,
        title: 'Gift ideas',
        icon: Icons.card_giftcard,
        tint: Colors.purple,
      ),
      (database) async {
        await database.saveRecord(RecordKind.occasions, {
          'title': 'Moving day',
          'date': dateValue(date),
          'recurrence': 'One-off',
        });
        final occasion = (await database.loadRecords(
          RecordKind.occasions,
        )).single;
        await database.saveRecord(RecordKind.people, {
          'title': 'Emma',
          'giftOccasions': 'occasion-${occasion.id}',
        });
        final emma = (await database.loadRecords(RecordKind.people)).single;
        await database.saveRecord(RecordKind.gifts, {
          'title': 'Toolbox',
          'person': 'Emma',
          'personId': '${emma.id}',
          ...giftOccasionFields(occasion),
        });
        await database.saveRecord(RecordKind.tasks, {
          'title': 'Arrange and buy a gift for Emma: Moving day',
          'autoGift': '${emma.id}:occasion-${occasion.id}:${dateValue(date)}',
        });
      },
    );
    Future<(String?, String?)> saved() async => (
      (await database.loadRecords(RecordKind.gifts)).single.fields['status'],
      (await database.loadRecords(RecordKind.tasks)).single.fields['complete'],
    );
    await tap(tester, find.text('Toolbox'));
    await tap(tester, button('Mark as bought'));
    expect(await saved(), ('Bought', 'yes'));
    // It's folded away with everything else that's bought.
    await tap(tester, find.text('Bought (1)'));
    await tap(tester, find.text('Toolbox'));
    await tap(tester, button('Put it back to buy'));
    expect(await saved(), ('To buy', 'no'));
  });

  testWidgets('a step before a renewal can be renamed and deleted', (
    tester,
  ) async {
    late int id;
    final database = await open(
      tester,
      (database) => PlanningPage(
        database: database,
        kind: RecordKind.renewals,
        title: 'Life Admin',
        icon: Icons.event_repeat,
        tint: Colors.blue,
        openRenewalId: id,
      ),
      (database) async {
        await database.saveRecord(RecordKind.renewals, {
          'title': 'Car insurance',
          'date': dateValue(DateUtils.addDaysToDate(DateTime.now(), 90)),
          'recurrence': 'Yearly',
          'tasks': writeOccasionTasks([
            planTask('Get 3 quotes'),
            planTask('Renew or switch'),
          ]),
        });
        id = (await database.loadRecords(RecordKind.renewals)).single.id;
      },
    );
    Future<Map<String, String>> fields() async =>
        (await database.loadRecords(RecordKind.renewals)).single.fields;
    await tester.ensureVisible(find.text('Get 3 quotes'));
    await tester.pumpAndSettle();
    await openAndEdit(tester, 'Get 3 quotes');
    await tester.enterText(find.byType(TextField), 'Ask the broker');
    await tap(tester, button('Save'));
    expect(
      readOccasionTasks((await fields())['tasks']).first.title,
      'Ask the broker',
    );
    // It still starts when it did.
    expect(stepLeadDays(await fields(), 'Ask the broker'), 42);
    await openAndPick(tester, 'Renew or switch', 'Delete');
    await tap(tester, button('Delete'));
    expect(readOccasionTasks((await fields())['tasks']), [
      planTask('Ask the broker'),
    ]);

    // The item itself has the pencil and ⋯ at the top.
    expect(find.byTooltip('Edit Car insurance'), findsOneWidget);
    await pickOption(tester, 'Car insurance', 'Delete');
    expect(find.text('Delete this reminder?'), findsOneWidget);
  });
}
