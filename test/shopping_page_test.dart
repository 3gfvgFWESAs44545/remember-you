import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/shopping/shopping_page.dart';

void main() {
  testWidgets('shopping settings reorder, rename and add aisles', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeSetting(
        'shoppingAisles',
        '[{"name":"Bakery","hidden":false},{"name":"Drinks","hidden":false},{"name":"Fresh","hidden":false}]',
      );
      await database.addItem('Bread', 'Bakery', '', '');
      await database.addItem('Water', 'Drinks', '', '');
      await database.addItem('Apples', 'Fresh', '', '');
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aisle order'), findsNothing);
    await tester.tap(find.byTooltip('Shopping settings: aisles, view, sounds'));
    await tester.pumpAndSettle();
    expect(find.text('Shopping settings'), findsOneWidget);

    final handles = find.byType(ReorderableDragStartListener);
    expect(handles, findsNWidgets(3));
    final start = tester.getCenter(handles.first);
    final end = tester.getCenter(handles.last) + const Offset(0, 24);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(0, 12));
    await tester.pumpAndSettle();
    await gesture.moveTo(end);
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      await database.readSetting('aisleOrder'),
      '["drinks","bakery","fresh"]',
    );

    await tester.tap(find.byTooltip('Edit Fresh'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Fruit & Veg');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      (await database.loadItems()).singleWhere((i) => i.name == 'Apples').aisle,
      'Fruit & Veg',
    );

    await tester.tap(find.text('New aisle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Garden');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Garden'), findsOneWidget);
    expect(
      await database.readSetting('aisleOrder'),
      '["drinks","bakery","fruit & veg","garden"]',
    );
  });

  testWidgets('keep till I finish leaves ticked items on the list', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.writeSetting('shoppingTicked', 'keep');
      await database.writeSetting('shoppingSounds', 'no');
      await database.addItem('Bread', 'Bakery', '', '');
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('Bread'), findsOneWidget);
    expect(find.text('Finish the trip'), findsOneWidget);
    expect(find.textContaining('Collected'), findsNothing);
    await tester.tap(find.text('Finish the trip'));
    await tester.pumpAndSettle();
    expect(find.text('Collected (1)'), findsOneWidget);
  });

  testWidgets('editing a catalogue entry keeps it collected and reusable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addItem('Bread', 'Bakery', '2', 'Sliced');
      await database.setChecked((await database.loadItems()).single.id, true);
      await database.addItem('Bread', 'Fresh', '', '');
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    final collected = find.text('Collected (1)');
    expect(find.text('Find a past item'), findsNothing);
    await tester.tap(collected);
    await tester.pumpAndSettle();
    final catalogueSearch = find.widgetWithText(TextField, 'Find a past item');
    await tester.enterText(catalogueSearch, 'bre');
    await tester.pumpAndSettle();
    await tester.tap(collected);
    await tester.pumpAndSettle();
    expect(find.text('Find a past item'), findsNothing);
    await tester.tap(collected);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(catalogueSearch).controller!.text, 'bre');
    final edit = find.descendant(
      of: find.byType(ExpansionTile),
      matching: find.byTooltip('Edit Bread'),
    );
    await tester.ensureVisible(edit);
    await tester.pumpAndSettle();
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(find.text('Edit shopping item'), findsOneWidget);
    Future<void> pickAisle(String name) async {
      await tester.tap(find.widgetWithText(TextFormField, 'Aisle'));
      await tester.pumpAndSettle();
      final option = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(name),
      );
      await tester.scrollUntilVisible(
        option,
        120,
        scrollable: find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
    }

    await pickAisle('Fresh');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('That item is already saved in this aisle.'),
      findsOneWidget,
    );

    await pickAisle('Frozen');
    await tester.enterText(find.widgetWithText(TextFormField, 'Quantity'), '3');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final frozen = (await database.loadItems()).singleWhere(
      (item) => item.aisle == 'Frozen',
    );
    expect(frozen.checked, isTrue);
    expect(frozen.quantity, '3');
    expect(frozen.notes, 'Sliced');
    final restore = find.byTooltip('Re-add Bread');
    await tester.ensureVisible(restore);
    await tester.pumpAndSettle();
    await tester.tap(restore);
    await tester.pumpAndSettle();
    expect(collected, findsNothing);
    expect(find.text('Bread × 3'), findsOneWidget);
    expect(
      (await database.loadItems())
          .singleWhere((item) => item.id == frozen.id)
          .checked,
      isFalse,
    );
  });

  testWidgets('the round add button opens the only new item form', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    final button = find.byType(FloatingActionButton);
    expect(
      tester.widget<FloatingActionButton>(button).shape,
      isA<CircleBorder>(),
    );
    expect(
      find.descendant(of: button, matching: find.byIcon(Icons.add)),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Add item'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('Aisle'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Item'),
      'Lemonade',
    );
    await tester.pump();
    await tester.tap(find.text('Add new item'));
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    try {
      await tester.pump();
      final item = tester
          .getSemantics(find.widgetWithText(TextFormField, 'Item'))
          .getSemanticsData();
      expect(item.label, 'Item');
      expect(item.flagsCollection.isTextField, isTrue);
      // The aisle is picked from a list, so it reads as a button.
      final aisle = tester
          .getSemantics(find.widgetWithText(TextFormField, 'Aisle'))
          .getSemanticsData();
      expect(aisle.label, 'Aisle');
      expect(aisle.value, 'Choose an aisle');
      expect(aisle.flagsCollection.isButton, isTrue);
    } finally {
      semantics.dispose();
    }
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Pick an aisle for this item'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextFormField, 'Aisle'));
    await tester.pumpAndSettle();
    final drinks = find.text('Drinks');
    await tester.ensureVisible(drinks);
    await tester.pumpAndSettle();
    await tester.tap(drinks);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Drinks'), findsOneWidget);
    expect(find.text('Lemonade'), findsOneWidget);
    expect((await database.loadItems()).single.aisle, 'Drinks');
  });

  testWidgets('saved items with the same name can be re-added by aisle', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addItem('Bread', 'Bakery', '1', '');
      await database.addItem('Bread', 'Frozen', '2', 'Gluten free');
      for (final item in await database.loadItems()) {
        await database.setChecked(item.id, true);
      }
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add item'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Item'), 'Bread');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Bakery'), findsOneWidget);
    final frozenSuggestion = find.widgetWithText(ListTile, 'Frozen');
    expect(frozenSuggestion, findsOneWidget);
    await tester.tap(frozenSuggestion);
    await tester.pumpAndSettle();
    final items = await database.loadItems();
    expect(items.length, 2);
    expect(items.singleWhere((item) => item.aisle == 'Bakery').checked, isTrue);
    final frozen = items.singleWhere((item) => item.aisle == 'Frozen');
    expect(frozen.checked, isFalse);
    expect(frozen.notes, 'Gluten free');
  });

  testWidgets('collecting an item offers Undo for about ten seconds', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addItem('Chips', 'Treats & Snacks', '', '');
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Chips'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Chips collected'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Undo'), findsNothing);
    expect((await database.loadItems()).single.checked, isTrue);
  });

  testWidgets('confirmed catalogue deletion removes the past item', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addItem('Sourdough', 'Bakery', '2', 'Sliced');
      await database.setChecked((await database.loadItems()).single.id, true);
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Collected (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete Sourdough'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect((await database.loadItems()).single.name, 'Sourdough');
    await tester.tap(find.byTooltip('Delete Sourdough'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete item'));
    await tester.pumpAndSettle();
    expect(await database.loadItems(), isEmpty);
    expect(find.text('Collected (1)'), findsNothing);
  });

  testWidgets('the add dialog restores a past item with its details', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.addItem('Sourdough', 'Bakery', '2', 'Sliced');
      await database.setChecked((await database.loadItems()).single.id, true);
    });
    await tester.pumpWidget(
      MaterialApp(home: ShoppingPage(database: database)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add item'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextFormField)).first,
      'sour',
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Sourdough')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sourdough × 2'), findsOneWidget);
    expect(find.text('Bakery'), findsOneWidget);
    expect(find.text('Sliced'), findsOneWidget);
  });
}
