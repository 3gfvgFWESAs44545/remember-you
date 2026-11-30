import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/recommendations/recommendations_page.dart';
import 'package:remember_you/features/settings/dock_editor_page.dart';

void main() {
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
    for (final label in ['More', 'Settings', 'Bottom navigation']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    // Pin Gifts ahead of Shopping. More must stay available.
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
    await tester.tap(find.text('Gifts'));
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
      final picker = find.byWidgetPredicate(
        (widget) => widget is DropdownButtonFormField,
      );
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Game').last);
      await tester.pumpAndSettle();
      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Tunic'), findsOneWidget);
      expect(find.text('The Iron Giant'), findsNothing);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text('TV show').last);
      await tester.pumpAndSettle();
      expect(find.text('No recommendations in this category.'), findsOneWidget);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All categories').last);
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
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Recommendations'), findsNothing);
      await tester.tap(find.text('Optional lists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Recommendations'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quick add'));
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

  testWidgets('persistent dock opens More, Settings and quick-add forms', (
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

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Life Admin'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Sync & backup'), findsOneWidget);
    expect(find.text('Life Admin'), findsNothing);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Shopping'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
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

    await tester.tap(find.byTooltip('Quick add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shopping list item'));
    await tester.pumpAndSettle();
    expect(find.text('Add shopping item'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    for (final (action, editor) in [
      ('Gift idea', 'What’s the gift idea?'),
      ('Person', 'Add person'),
    ]) {
      await tester.tap(find.byTooltip('Quick add'));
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

    await tester.tap(find.byTooltip('Quick add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Life Admin reminder'));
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

    await tester.tap(find.byTooltip('Quick add'));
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
    await tester.tap(find.text('Thanksgiving'));
    await tester.pumpAndSettle();
    expect(find.text('US Thanksgiving'), findsOneWidget);
  });

  testWidgets('switching from Occasions to Shopping does not expose Home', (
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
    await tester.tap(find.text('Shopping'));
    await tester.pump();
    expect(find.text('Here’s what’s coming up.'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Shopping List'), findsOneWidget);
  });
}
