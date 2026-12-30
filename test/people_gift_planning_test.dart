import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/people/people_page.dart';
import 'package:remember_you/features/occasions/planning_page.dart';

import 'support/item_sheet.dart';
import 'support/quick_add.dart';

void main() {
  testWidgets('People opens linked gift ideas and preselects the recipient', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    late final int rowanId;
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.people, {
        'title': 'Rowan',
        'date': '1990-12-15',
      });
      rowanId = (await database.loadRecords(RecordKind.people)).single.id;
      await database.saveRecord(RecordKind.people, {'title': 'Morgan'});
      await database.saveRecord(RecordKind.gifts, {
        'title': 'Baking book',
        'person': 'Previous name',
        'personId': '$rowanId',
      });
      await database.saveRecord(RecordKind.gifts, {
        'title': 'Garden seeds',
        'person': 'Rowan',
      });
      await database.saveRecord(RecordKind.gifts, {
        'title': 'Board game',
        'person': 'Morgan',
      });
    });
    await tester.pumpWidget(MaterialApp(home: PeoplePage(database: database)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rowan'));
    await tester.pumpAndSettle();
    await pickOption(tester, 'Rowan', 'Gift ideas');
    expect(find.text('Gifts for Rowan'), findsOneWidget);
    expect(find.text('Baking book'), findsOneWidget);
    expect(find.text('Garden seeds'), findsOneWidget);
    expect(find.text('Previous name'), findsNothing);
    expect(find.text('Board game'), findsNothing);

    await quickAdd(tester, 'gift');
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Gift idea name'),
      'Sketchbook',
    );
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Is it for an occasion?'), findsOneWidget);
    await tester.tap(find.text('Birthday'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add more details'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Which shop?'),
      'Art shop',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'What’s the price?'),
      '£12',
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save gift idea'));
    await tester.pumpAndSettle();
    final newGift = (await database.loadRecords(
      RecordKind.gifts,
    )).singleWhere((gift) => gift.fields['title'] == 'Sketchbook');
    expect(newGift.fields['personId'], '$rowanId');
    expect(newGift.fields['visibility'], 'Private surprise');
    expect(newGift.fields['shop'], 'Art shop');
    expect(newGift.fields['cost'], '£12');
    expect(newGift.fields['occasion'], 'Birthday');
    expect(newGift.fields['birthdayGiftYear'], isNotNull);
  });

  testWidgets('gift search matches a recipient or occasion and can be reset', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.gifts, {
        'title': 'Baking book',
        'person': 'Rowan',
      });
      await database.saveRecord(RecordKind.gifts, {
        'title': 'Board game',
        'occasion': 'Christmas',
      });
    });
    await tester.pumpWidget(
      MaterialApp(
        home: PlanningPage(
          database: database,
          kind: RecordKind.gifts,
          title: 'Gifts',
          icon: Icons.card_giftcard,
          tint: Colors.purple,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final search = find.widgetWithText(TextField, 'Search gifts');
    await tester.enterText(search, 'rowan');
    await tester.pumpAndSettle();
    expect(find.text('Baking book'), findsOneWidget);
    expect(find.text('Board game'), findsNothing);
    await tester.enterText(search, 'christmas');
    await tester.pumpAndSettle();
    expect(find.text('Board game'), findsOneWidget);
    expect(find.text('Baking book'), findsNothing);
    await tester.tap(find.byTooltip('Clear gift search'));
    await tester.pumpAndSettle();
    expect(find.text('Baking book'), findsOneWidget);
    expect(find.text('Board game'), findsOneWidget);
  });

  group('Gift ideas', () {
    Future<AppDatabase> openGifts(
      WidgetTester tester,
      List<Map<String, String>> gifts,
    ) async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        for (final gift in gifts) {
          await database.saveRecord(RecordKind.gifts, gift);
        }
      });
      await tester.pumpWidget(
        MaterialApp(
          home: PlanningPage(
            database: database,
            kind: RecordKind.gifts,
            title: 'Gift ideas',
            icon: Icons.card_giftcard,
            tint: Colors.purple,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return database;
    }

    /// The titles showing, from the top down.
    List<String> shown(WidgetTester tester, List<String> titles) {
      final places = {
        for (final title in titles)
          if (find.text(title).evaluate().isNotEmpty)
            title: tester.getTopLeft(find.text(title)).dy,
      };
      return places.keys.toList()
        ..sort((a, b) => places[a]!.compareTo(places[b]!));
    }

    Future<void> pick(WidgetTester tester, String row, String choice) async {
      await tester.tap(find.byTooltip('Gift options'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, row));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, choice).last);
      await tester.pumpAndSettle();
    }

    testWidgets('puts new ideas first and folds away what’s bought', (
      tester,
    ) async {
      await openGifts(tester, [
        {'title': 'Apron', 'person': 'Rowan'},
        {'title': 'Teapot', 'person': 'Morgan', 'status': 'Bought'},
        {'title': 'Scarf', 'person': 'Morgan', 'status': 'Given'},
        {'title': 'Zebra print', 'person': 'Alex', 'status': 'To buy'},
      ]);
      const titles = ['Apron', 'Teapot', 'Scarf', 'Zebra print'];
      expect(shown(tester, titles), ['Zebra print', 'Apron']);

      await tester.tap(find.text('Bought (2)'));
      await tester.pumpAndSettle();
      expect(shown(tester, titles), [
        'Zebra print',
        'Apron',
        'Scarf',
        'Teapot',
      ]);

      // Buying one moves it down with the others.
      await tester.tap(find.text('Zebra print'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as bought'));
      await tester.pumpAndSettle();
      expect(find.text('Bought (3)'), findsOneWidget);
      expect(shown(tester, titles).first, 'Apron');
    });

    testWidgets('searching finds what’s bought without opening it', (
      tester,
    ) async {
      await openGifts(tester, [
        {'title': 'Teapot', 'person': 'Morgan', 'status': 'Bought'},
      ]);
      expect(find.textContaining('Everything’s bought'), findsOneWidget);
      expect(find.text('Teapot'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextField, 'Search gifts'),
        'morgan',
      );
      await tester.pumpAndSettle();
      expect(find.text('Teapot'), findsOneWidget);
    });

    testWidgets('shows only what’s left to get, or only what’s bought', (
      tester,
    ) async {
      await openGifts(tester, [
        {'title': 'Apron'},
        {'title': 'Teapot', 'status': 'Bought'},
      ]);
      await pick(tester, 'Show', 'Still to get');
      expect(find.text('Apron'), findsOneWidget);
      expect(find.text('Bought (1)'), findsNothing);
      await pick(tester, 'Show', 'Bought');
      expect(find.text('Apron'), findsNothing);
      expect(find.text('Teapot'), findsOneWidget);
    });

    testWidgets('sorts by person, occasion and name, and remembers it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 3000);
      addTearDown(tester.view.reset);
      final now = DateTime.now();
      final soon = dateValue(DateTime(now.year, now.month, now.day + 5));
      final later = dateValue(DateTime(now.year, now.month, now.day + 50));
      final gone = dateValue(DateTime(now.year, now.month, now.day - 5));
      final database = await openGifts(tester, [
        {
          'title': 'Mug',
          'person': 'Rowan',
          'occasion': 'Christmas',
          'occasionDate': later,
        },
        {
          'title': 'Book',
          'person': 'alex',
          'occasion': 'Anniversary',
          'occasionDate': soon,
        },
        {'title': 'Puzzle'},
        {
          'title': 'Candle',
          'person': 'Alex',
          'occasion': 'Easter',
          'occasionDate': gone,
        },
      ]);
      const titles = ['Mug', 'Book', 'Puzzle', 'Candle'];
      expect(shown(tester, titles), ['Candle', 'Puzzle', 'Book', 'Mug']);

      await pick(tester, 'Sort by', 'Who it’s for');
      expect(shown(tester, titles), ['Candle', 'Book', 'Mug', 'Puzzle']);
      expect(find.text('NO ONE CHOSEN YET'), findsOneWidget);

      await pick(tester, 'Sort by', 'Occasion');
      expect(shown(tester, titles), ['Book', 'Mug', 'Candle', 'Puzzle']);

      await pick(tester, 'Sort by', 'A to Z');
      expect(shown(tester, titles), ['Book', 'Candle', 'Mug', 'Puzzle']);
      expect(await database.readSetting('giftIdeasSort'), 'name');
    });
  });
}
