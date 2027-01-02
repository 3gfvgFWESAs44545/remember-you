import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/recommendations/recommendations_page.dart';
import 'package:remember_you/features/settings/dock_editor_page.dart';

void main() {
  testWidgets('Quick add asks for a gift or a task before anything else', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 720);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeOptionalLists(AppList.optional.toSet());
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();

    final quickAdd = find.byTooltip('Jot something down');
    await tester.tap(quickAdd);
    await tester.pumpAndSettle();
    expect(find.text('What are you adding?'), findsOneWidget);
    expect(find.text('A gift'), findsOneWidget);
    expect(find.text('SOMETHING ELSE'), findsOneWidget);
    // Gift and task sit below everything else, nearest the thumb.
    expect(
      tester.getCenter(find.text('A task')).dy,
      greaterThan(tester.getCenter(find.text('Person')).dy),
    );
    expect(find.text('Add an occasion'), findsNothing);
    await tester.tap(find.text('A task'));
    await tester.pumpAndSettle();
    expect(find.text('New task'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).first,
      'Book the dog groomer',
    );
    await tester.tap(find.text('Save task'));
    await tester.pumpAndSettle();
    expect(find.text('New task'), findsNothing);
    final tasks = await tester.runAsync(
      () => database.loadRecords(RecordKind.tasks),
    );
    expect(tasks!.single.fields['title'], 'Book the dog groomer');

    await tester.tap(quickAdd);
    await tester.pumpAndSettle();
    await tester.tap(find.text('A gift'));
    await tester.pumpAndSettle();
    expect(find.text('What’s the gift idea?'), findsOneWidget);
    await tester.tap(find.byTooltip('Cancel gift idea'));
    await tester.pumpAndSettle();

    // On Occasions, the sheet offers a big Add an occasion at the bottom.
    await tester.tap(find.text('Occasions'));
    await tester.pumpAndSettle();
    await tester.tap(quickAdd);
    await tester.pumpAndSettle();
    final addOccasion = find.text('Add an occasion');
    expect(addOccasion, findsOneWidget);
    expect(
      tester.getCenter(addOccasion).dy,
      greaterThan(tester.getCenter(find.text('A gift')).dy),
    );
    expect(find.widgetWithText(ListTile, 'Occasion'), findsNothing);
    await tester.tap(addOccasion);
    await tester.pumpAndSettle();
    expect(find.text('Add an occasion'), findsOneWidget);
  });

  testWidgets('the navigation editor can pin a list and reorder the dock', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    for (final destination in [
      find.text('More'),
      find.text('Settings'),
      find.text('Bottom bar'),
    ]) {
      await tester.tap(destination);
      await tester.pumpAndSettle();
    }
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    // Pin Gift ideas ahead of People. Lists must stay available.
    list.onReorderItem!(6, 3);
    await tester.pumpAndSettle();
    list.onReorderItem!(2, 0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await loadDock(database, enabledLists: const {}), [
      DockDestination.add,
      DockDestination.home,
      DockDestination.occasions,
      DockDestination.gifts,
      DockDestination.more,
    ]);
    await tester.tap(find.text('Gift ideas'));
    await tester.pumpAndSettle();
    expect(find.text('Ideas, budgets and surprises'), findsOneWidget);
  });

  testWidgets(
    'recommendation categories filter both unfinished and finished items',
    (tester) async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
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
      Future<void> show(String category) async {
        await tester.tap(find.byTooltip('Recommendation options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show'));
        await tester.pumpAndSettle();
        final option = find.widgetWithText(ListTile, category).last;
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();
      }

      await show('Game');
      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Tunic'), findsOneWidget);
      expect(find.text('The Iron Giant'), findsNothing);
      await show('TV show');
      expect(find.text('No recommendations in this category.'), findsOneWidget);
      await show('All categories');
      expect(find.text('The Iron Giant'), findsOneWidget);
    },
  );

  testWidgets(
    'optional recommendations save the friend and prompt on completion',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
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
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Recommendations'), findsNothing);
      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose lists').last);
      await tester.pumpAndSettle();
      final recommendationsSwitch = find.descendant(
        of: find.widgetWithText(ListTile, 'Recommendations'),
        matching: find.byType(Switch),
      );
      await tester.ensureVisible(recommendationsSwitch);
      await tester.pumpAndSettle();
      await tester.tap(recommendationsSwitch);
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
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'The Iron Giant'),
          matching: find.byType(Checkbox),
        ),
      );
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
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'The Iron Giant'),
          matching: find.byType(Checkbox),
        ),
      );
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
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Backup'), findsOneWidget);
    expect(find.text('Personal mode'), findsOneWidget);
    for (final page in ['Help & feedback', 'Get involved']) {
      await tester.scrollUntilVisible(find.text(page), 200);
      await tester.pumpAndSettle();
      await tester.tap(find.text(page));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, page), findsOneWidget);
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
    }
    // Settings opens from More, so Back returns there.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Life Admin'), findsOneWidget);
    expect(find.text('Shopping'), findsOneWidget);
    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('People'), findsWidgets);
    expect(find.byType(BackButton), findsNothing);

    await tester.tap(find.text('Occasions'));
    await tester.pumpAndSettle();
    expect(find.text('Plan ahead for dates that matter'), findsOneWidget);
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
      ('A gift', 'What’s the gift idea?'),
      ('Person', 'Who are you adding?'),
    ]) {
      await tester.tap(find.byTooltip('Jot something down'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(find.text(editor), findsOneWidget);
      if (action == 'A gift') {
        await tester.tap(find.byTooltip('Cancel gift idea'));
      } else {
        await tester.tap(find.byType(CloseButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Home'));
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
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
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
    expect(
      tester.getBottomRight(find.text('Plan 5')).dy,
      lessThan(tester.getTopLeft(dock).dy),
    );
  });

  testWidgets('switching from Occasions to Lists does not expose Home', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    expect(find.text('Remember You'), findsNothing);
    await tester.tap(find.text('Occasions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pump();
    expect(find.text('Today’s page'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Shopping'), findsOneWidget);
  });

  testWidgets('areas taken off the bottom bar stay reachable from Lists', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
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
    expect(find.text('People'), findsNothing);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('People'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('People options'), findsOneWidget);
  });

  testWidgets('More has squares for Gift ideas and, last, Settings', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      for (final (title, status) in [
        ('Scarf', 'Idea'),
        ('Mug', 'Idea'),
        ('Book', 'Bought'),
      ]) {
        await database.saveRecord(RecordKind.gifts, {
          'title': title,
          'status': status,
        });
      }
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    // Shopping and Life Admin start switched on.
    expect(find.text('3 lists in this notebook'), findsOneWidget);
    expect(find.text('2 still to get'), findsOneWidget);
    Offset at(String title) => tester.getCenter(find.text(title));
    expect(at('Settings').dy, closeTo(at('Gift ideas').dy, 5));
    expect(at('Settings').dx, greaterThan(at('Gift ideas').dx));

    // Changing the lists and the bottom bar from Settings shows here at once.
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lists'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bottom bar'));
    await tester.pumpAndSettle();
    final bar = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    // Gift ideas takes the place of People.
    bar.onReorderItem!(6, 3);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('4 lists in this notebook'), findsOneWidget);
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    // Like the other lists, Gift ideas keeps its square when it's pinned.
    expect(find.text('Gift ideas'), findsNWidgets(2));
    await tester.tap(find.text('2 still to get'));
    await tester.pumpAndSettle();
    expect(find.text('Ideas, budgets and surprises'), findsOneWidget);
  });

  testWidgets('every area but Home has one ⋯ button, and none has a gear', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Family dinner',
        'date': '2027-03-01',
      });
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.settings_outlined), findsNothing);

    Future<void> openOptions(
      String area,
      String label,
      List<String> rows,
    ) async {
      await tester.tap(find.text(area).last);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.settings_outlined), findsNothing);
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
      for (final row in rows) {
        expect(find.text(row), findsOneWidget);
      }
    }

    await openOptions('Occasions', 'Occasion options', [
      'Show',
      'Occasion settings',
    ]);
    // The bottom bar is behind the menu, so a tap there only closes it.
    expect(find.text('People').hitTestable(), findsNothing);
    await tester.tap(find.text('Occasion settings'));
    await tester.pumpAndSettle();
    expect(find.text('Milestones'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await openOptions('People', 'People options', [
      'All gift ideas',
      'People settings',
    ]);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    await openOptions('More', 'More options', ['Bottom bar']);
    await tester.tap(find.text('Choose lists').last);
    await tester.pumpAndSettle();
    expect(find.text('Lists settings'), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
  });
}
