import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/recommendations/recommendations_page.dart';
import 'package:remember_you/features/settings/dock_editor_page.dart';

void main() {
  testWidgets(
    'Quick add pins the current list action below its other options',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 620);
      addTearDown(tester.view.reset);
      final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        await database.writeOptionalLists(OptionalList.values.toSet());
      });
      await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tasks'));
      await tester.pumpAndSettle();
      expect(find.text('Add task'), findsNothing);
      expect(find.text('Tap + to add your first task.'), findsOneWidget);

      final quickAdd = find.byTooltip('Jot something down');
      final task = find.widgetWithText(ListTile, 'Task');
      final shopping = find.widgetWithText(ListTile, 'Shopping item');
      await tester.tap(quickAdd);
      await tester.pumpAndSettle();
      expect(task, findsOneWidget);
      expect(task.hitTestable(), findsOneWidget);
      expect(
        tester.getCenter(task).dy,
        greaterThan(tester.getCenter(shopping).dy),
      );
      await tester.tap(task);
      await tester.pumpAndSettle();
      expect(find.text('New task'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField),
        'Book the dog groomer',
      );
      await tester.tap(find.text('Save task'));
      await tester.pumpAndSettle();
      expect(find.text('Book the dog groomer'), findsOneWidget);
      expect(find.text('New task'), findsNothing);

      await tester.tap(find.text('Lists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Shopping'));
      await tester.pumpAndSettle();
      await tester.tap(quickAdd);
      await tester.pumpAndSettle();
      expect(shopping.hitTestable(), findsOneWidget);
      expect(
        tester.getCenter(shopping).dy,
        greaterThan(tester.getCenter(task).dy),
      );
    },
  );

  testWidgets('the navigation editor can pin a list and reorder the dock', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    for (final destination in [
      find.byTooltip('Settings'),
      find.text('Bottom bar'),
    ]) {
      await tester.tap(destination);
      await tester.pumpAndSettle();
    }
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    // Pin Gift ideas ahead of Birthdays. Lists must stay available.
    list.onReorder!(6, 3);
    await tester.pumpAndSettle();
    list.onReorder!(2, 0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await loadDock(database, optionalLists: const {}), [
      DockDestination.add,
      DockDestination.home,
      DockDestination.occasions,
      DockDestination.gifts,
      DockDestination.more,
    ]);
    await tester.tap(find.text('Gift ideas'));
    await tester.pumpAndSettle();
    expect(
      find.text('Keep ideas, budgets and surprises in one place.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'recommendation categories filter both unfinished and finished items',
    (tester) async {
      final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        for (final (title, category, finished) in [
          ('Portal 2', 'game', false),
          ('Tunic', 'game', true),
          ('The Iron Giant', 'movie', true),
        ]) {
          await database.saveRecord(RecordKind.recommendations, {
            'title': title,
            'category': category,
            'finished': finished ? 'yes' : 'no',
          });
        }
      });
      await tester.pumpWidget(
        MaterialApp(home: RecommendationsPage(database: database)),
      );
      await tester.pumpAndSettle();
      final picker = find.byTooltip('Filter');
      Finder option(String label) => find.descendant(
        of: find.byWidgetPredicate((widget) => widget is CheckedPopupMenuItem),
        matching: find.text(label),
      );
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(option('Game'));
      await tester.pumpAndSettle();
      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Tunic'), findsOneWidget);
      expect(find.text('The Iron Giant'), findsNothing);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(option('TV show'));
      await tester.pumpAndSettle();
      expect(find.text('No recommendations in this category.'), findsOneWidget);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(option('All categories'));
      await tester.pumpAndSettle();
      expect(find.text('The Iron Giant'), findsOneWidget);
    },
  );

  testWidgets(
    'optional recommendations save the friend and prompt on completion',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(database.initialize);
      final messenger = tester.binding.defaultBinaryMessenger;
      String? message;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          message = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lists'));
      await tester.pumpAndSettle();
      expect(find.text('Recommendations'), findsNothing);
      await tester.tap(
        find.byTooltip(
          'Lists settings: switch lists on or off and reorder them',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Recommendations'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Recommendations'), findsOneWidget);
      await tester.tap(find.byTooltip('Jot something down'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recommendation'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title'),
        'The Iron Giant',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Recommended by'),
        'Avery',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Movie · From Avery'), findsOneWidget);
      expect(find.textContaining('Added'), findsOneWidget);
      await tester.tap(find.widgetWithText(CheckboxListTile, 'The Iron Giant'));
      await tester.pumpAndSettle();
      expect(find.text('Let Avery know?'), findsOneWidget);
      expect(message, isNull);
      await tester.tap(find.text('Copy message'));
      await tester.pumpAndSettle();
      expect(
        message,
        'Hi Avery, I watched The Iron Giant. Thanks for recommending it!',
      );
      expect(find.text('Finished'), findsOneWidget);
      final record = (await database.loadRecords(
        RecordKind.recommendations,
      )).single;
      expect(DateTime.tryParse(record.fields['addedAt']!), isNotNull);
      expect(record.fields['finished'], 'yes');
      await tester.tap(find.widgetWithText(CheckboxListTile, 'The Iron Giant'));
      await tester.pumpAndSettle();
      expect(find.text('Let Avery know?'), findsNothing);
      expect(find.text('1 to try'), findsOneWidget);
    },
  );

  test('Thanksgiving and St Patrick’s Day recur on their calendar dates', () {
    expect(OccasionPreset.thanksgiving.inYear(2026), DateTime(2026, 11, 26));
    expect(OccasionPreset.thanksgiving.inYear(2027), DateTime(2027, 11, 25));
    expect(OccasionPreset.stPatricks.inYear(2027), DateTime(2027, 3, 17));
  });

  testWidgets('persistent dock opens Lists, Settings and quick-add forms', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Sync & backup'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lists'));
    await tester.pumpAndSettle();
    expect(find.text('Life Admin'), findsOneWidget);
    expect(find.text('Shopping'), findsOneWidget);
    await tester.tap(find.text('Birthdays'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Birthdays'), findsWidgets);
    expect(find.byType(BackButton), findsNothing);

    await tester.tap(find.text('Occasions'));
    await tester.pumpAndSettle();
    expect(
      find.text('Give yourself time to plan for the dates that matter.'),
      findsOneWidget,
    );
    expect(find.byType(BackButton), findsNothing);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Jot something down'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shopping item'));
    await tester.pumpAndSettle();
    expect(find.text('Add shopping item'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    for (final (action, editor) in [
      ('Gift idea', 'What’s the gift idea?'),
      ('Birthday', 'Add person'),
    ]) {
      await tester.tap(find.byTooltip('Jot something down'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(find.text(editor), findsOneWidget);
      if (action == 'Gift idea') {
        await tester.tap(find.byTooltip('Cancel gift idea'));
      } else {
        await tester.tap(find.text('Cancel'));
      }
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byTooltip('Jot something down'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Life Admin item'));
    await tester.pumpAndSettle();
    expect(find.text('Custom reminder'), findsOneWidget);
    await tester.tap(find.text('Boiler service').last);
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(TextFormField, 'Boiler service'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Jot something down'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Occasion'));
    await tester.pumpAndSettle();
    expect(find.text('Add an occasion'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Thanksgiving'),
      250,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('occasion-presets')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.ensureVisible(find.text('Thanksgiving'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thanksgiving'));
    await tester.pumpAndSettle();
    expect(find.text('US Thanksgiving'), findsOneWidget);
  });

  testWidgets('Home stops above the dock and leaves room for its last card', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 520);
    addTearDown(tester.view.reset);
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      for (var index = 1; index <= 5; index++) {
        await database.saveRecord(RecordKind.occasions, {
          'title': 'Plan $index',
          'date': dateValue(DateUtils.addDaysToDate(DateTime.now(), index)),
          'recurrence': 'One-off',
        });
      }
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    final list = find.byType(ListView);
    final dock = find.byTooltip('Jot something down');
    // The bar is solid, so the page stops above it instead of behind it.
    expect(
      tester.getBottomRight(list).dy,
      lessThanOrEqualTo(tester.getTopLeft(dock).dy),
    );

    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    // The lazy list measures more cards as it scrolls, so settle twice.
    for (var pass = 0; pass < 2; pass++) {
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
    }
    final lastCard = find.ancestor(
      of: find.text('Plan 5'),
      matching: find.byType(Card),
    );
    expect(
      tester.getBottomRight(lastCard).dy,
      lessThan(tester.getTopLeft(dock).dy),
    );
  });

  testWidgets('switching from Occasions to Lists does not expose Home', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    expect(find.text('Remember You'), findsNothing);
    await tester.tap(find.text('Occasions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lists'));
    await tester.pump();
    expect(find.text('Today’s page'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Shopping'), findsOneWidget);
  });

  testWidgets('areas taken off the bottom bar stay reachable from Lists', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeSetting(
        dockSettingKey,
        '["home","add","shopping","gifts","more"]',
      );
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    expect(find.text('Birthdays'), findsNothing);
    await tester.tap(find.text('Lists'));
    await tester.pumpAndSettle();
    expect(find.text('NOT ON YOUR BOTTOM BAR'), findsOneWidget);
    await tester.ensureVisible(find.text('Birthdays'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Birthdays'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('All gift ideas'), findsOneWidget);
  });
}
