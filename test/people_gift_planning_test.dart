import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/planning/planning_page.dart';

import 'support/quick_add.dart';

void main() {
  testWidgets('People opens linked gift ideas and preselects the recipient', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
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
    await tester.pumpWidget(
      MaterialApp(
        home: PlanningPage(
          database: database,
          kind: RecordKind.people,
          title: 'People',
          icon: Icons.people_outline,
          tint: Colors.pink,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rowan'));
    await tester.pumpAndSettle();
    if (find.byTooltip('Person details').evaluate().isNotEmpty) {
      await tester.tap(find.byTooltip('Person details'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Gift ideas'));
    await tester.pumpAndSettle();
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
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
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
}
