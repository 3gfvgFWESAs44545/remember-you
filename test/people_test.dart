import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/keep_in_touch.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/people/people_gifts.dart';
import 'package:remember_you/features/people/people_page.dart';

import 'support/quick_add.dart';

void main() {
  test(
    'gift tasks are added once, 4 weeks before, and not after a delete',
    () async {
      final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      await database.saveRecord(RecordKind.people, {
        'title': 'Emma',
        'date': '1992-12-16',
        'giftOccasions': 'birthday,christmas',
      });
      // 30 days before Emma's birthday: too early for either.
      expect(await addDueGiftTasks(database, now: DateTime(2026, 11, 16)), 0);
      // 11 December: both are within 4 weeks.
      expect(await addDueGiftTasks(database, now: DateTime(2026, 12, 11)), 2);
      expect(await addDueGiftTasks(database, now: DateTime(2026, 12, 12)), 0);
      final tasks = await database.loadRecords(RecordKind.tasks);
      final titles = {for (final task in tasks) task.fields['title']};
      expect(titles, {
        'Arrange and buy a birthday gift for Emma',
        'Arrange and buy a Christmas gift for Emma',
      });
      final christmas = tasks.firstWhere(
        (task) => task.fields['occasion'] == 'Christmas',
      );
      expect(christmas.fields['date'], '2026-12-20');

      await skipGiftTask(database, christmas.fields['autoGift']!);
      await database.deleteRecord(RecordKind.tasks, christmas.id);
      expect(await addDueGiftTasks(database, now: DateTime(2026, 12, 13)), 0);

      await database.writeSetting(peopleAutoGiftTasksKey, 'no');
      expect(await addDueGiftTasks(database, now: DateTime(2027, 12, 1)), 0);
    },
  );

  test('Easter can be ticked and gets its own gift task', () async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await database.initialize();
    await database.saveRecord(RecordKind.people, {
      'title': 'Milo',
      'giftOccasions': 'christmas,easter',
    });
    expect(giftOccasionsOf({'giftOccasions': 'christmas,easter'}), {
      GiftOccasion.christmas,
      GiftOccasion.easter,
    });
    // Easter Sunday 2027 is 28 March, so 1 March is within 4 weeks.
    expect(
      GiftOccasion.easter.next(const {}, DateTime(2027, 1, 10)),
      DateTime(2027, 3, 28),
    );
    expect(await addDueGiftTasks(database, now: DateTime(2027, 2, 27)), 0);
    expect(await addDueGiftTasks(database, now: DateTime(2027, 3, 1)), 1);
    final task = (await database.loadRecords(RecordKind.tasks)).single;
    expect(task.fields['title'], 'Arrange and buy an Easter gift for Milo');
    expect(task.fields['occasion'], 'Easter');
    expect(task.fields['date'], '2027-03-23');
  });

  testWidgets('add a person in three steps, keep in touch and log a catch-up', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.reset);
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    await tester.pumpWidget(MaterialApp(home: PeoplePage(database: database)));
    await tester.pumpAndSettle();
    expect(find.text('No one here yet'), findsOneWidget);

    await quickAdd(tester, 'here');
    await tester.pumpAndSettle();
    expect(find.text('Who are you adding?'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Emma Smith');
    await tester.tap(find.text('Family'));
    await tester.enterText(find.byType(TextField).at(1), 'Sister');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('When do you buy Emma presents?'), findsOneWidget);
    // No birthday yet, so only Christmas from the defaults is ticked.
    final christmas = find.widgetWithText(CheckboxListTile, 'Christmas');
    expect(tester.widget<CheckboxListTile>(christmas).value, isTrue);
    final birthday = find.widgetWithText(CheckboxListTile, 'Birthday');
    expect(tester.widget<CheckboxListTile>(birthday).onChanged, isNull);
    await tester.tap(find.text('Valentine’s Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Keep in touch with Emma?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('keep-in-touch-switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Every 2 weeks'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Save person'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Save person'));
    await tester.pumpAndSettle();

    expect(find.text('Emma Smith'), findsOneWidget);
    expect(find.text('I BUY PRESENTS FOR'), findsOneWidget);
    expect(find.text('Valentine’s Day'), findsOneWidget);
    final people = await tester.runAsync(
      () => database.loadRecords(RecordKind.people),
    );
    expect(people!.single.fields['group'], 'Family');
    expect(people.single.fields['giftOccasions'], 'christmas,valentines');
    final keep = await tester.runAsync(database.loadKeepInTouch);
    expect(keep![people.single.id]!.gapDays, 14);

    // Log a call from the Keep in touch card.
    expect(find.byKey(const ValueKey('keep-in-touch-card')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('log-called')));
    await tester.pumpAndSettle();
    expect(find.text('How did you catch up?'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Talked about Spain');
    await tester.tap(find.text('Log catch-up'));
    await tester.pumpAndSettle();
    expect(find.text('Last called Emma today'), findsOneWidget);
    expect(find.text('Talked about Spain'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('FAMILY'), findsOneWidget);
    expect(find.textContaining('Sister'), findsOneWidget);
    expect(find.text('Keep in touch'), findsWidgets);
    expect(find.textContaining('Called today'), findsOneWidget);
  });

  test('birthday line says how old someone turns', () {
    final today = DateTime(2026, 12, 11);
    expect(birthdayLine({'date': '1992-12-15'}, today), 'Turns 34 on Tuesday');
    expect(birthdayLine({'date': '1900-12-11'}, today), 'Birthday today');
    expect(birthdayLine({}, today), isNull);
  });
}
