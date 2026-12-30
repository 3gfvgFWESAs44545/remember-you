import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/data/occasion_calendar.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/data/occasion_plans.dart';
import 'package:remember_you/features/occasions/planning_page.dart';

import 'support/quick_add.dart';

void main() {
  testWidgets(
    'People holds birthdays and Occasions keeps birthdays saved as occasions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      final today = DateTime.now();
      final birthday = DateUtils.addDaysToDate(today, 5);
      await tester.runAsync(() async {
        await database.initialize();
        await database.saveRecord(RecordKind.people, {
          'title': 'Avery',
          'date': dateValue(DateTime(1994, birthday.month, birthday.day)),
          'birthdayTaskYear': '${birthday.year}',
          'birthdayTasks': writeOccasionTasks([
            planTask('Choose a card', done: true),
            planTask('Bake the cake'),
          ]),
        });
        await database.saveRecord(RecordKind.people, {'title': 'James'});
        for (final (name, art, days) in [
          ('Leo turns 30', 'birthday', 22),
          ('Spooky night', 'halloween', 12),
          ('Our anniversary', 'anniversary', 16),
          ('Family dinner', 'custom', 18),
        ]) {
          await database.saveRecord(RecordKind.occasions, {
            'title': name,
            'occasionArt': art,
            'date': dateValue(DateUtils.addDaysToDate(today, days)),
            'recurrence': 'Yearly',
          });
        }
      });
      await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
      await tester.pumpAndSettle();

      // People holds everyone's birthdays.
      await tester.tap(find.text('People'));
      await tester.pumpAndSettle();
      expect(find.text('Avery'), findsOneWidget);
      expect(
        find.textContaining('Turns ${birthday.year - 1994}'),
        findsOneWidget,
      );
      expect(find.text('James'), findsOneWidget);
      expect(find.text('Leo turns 30'), findsNothing);
      // Tapping someone opens their page, and their birthday card opens
      // the full birthday plan.
      await tester.tap(find.text('Avery'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('person-birthday-plan')));
      await tester.pumpAndSettle();
      expect(find.text('Birthday plan'), findsOneWidget);
      expect(find.text('Bake the cake'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Birthdays saved as occasions stay with Occasions.
      await tester.tap(find.text('Occasions'));
      await tester.pumpAndSettle();
      expect(find.text("Avery's birthday"), findsNothing);
      final birthdayOccasion = find.text('Leo turns 30');
      await tester.scrollUntilVisible(birthdayOccasion, 200);
      await tester.tap(birthdayOccasion);
      await tester.pumpAndSettle();
      expect(find.text('Occasion plan'), findsOneWidget);
      expect(find.text('Add birthday starter checklist'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byTooltip('Occasion options'), -200);

      for (final (filter, title) in [
        ('Holidays', 'Spooky night'),
        ('Anniversaries', 'Our anniversary'),
        ('Other', 'Family dinner'),
        ('All', 'Spooky night'),
      ]) {
        await tester.tap(find.byTooltip('Occasion options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(filter));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
      }
      expect(find.text('1 thing left to do'), findsNothing);
    },
  );

  testWidgets(
    'a yearly occasion moves on once it has passed, with its gifts in history',
    (tester) async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        await database.saveRecord(RecordKind.occasions, {
          'title': 'Christmas',
          'date': '2025-12-25',
          'recurrence': 'Yearly',
        });
        final plan = (await database.loadRecords(RecordKind.occasions)).single;
        await database.saveRecord(RecordKind.gifts, {
          'title': 'Last year’s cookbook',
          'occasionId': '${plan.id}',
          'status': 'To buy',
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          home: PlanningPage(
            database: database,
            kind: RecordKind.occasions,
            title: 'Occasions',
            icon: Icons.event,
            tint: Colors.green,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Christmas'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      expect(find.text('Edit occasion'), findsOneWidget);
      expect(find.text('Mark occasion complete'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      expect(find.text('1 thing left to do'), findsNothing);
      expect(find.text('Last year’s cookbook'), findsNothing);
      await tester.tap(find.byTooltip('History'));
      await tester.pumpAndSettle();
      expect(find.text('Last year’s cookbook'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(CheckboxListTile, 'Last year’s cookbook'),
        findsNothing,
      );
      await quickAdd(tester, 'gift');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'New gift');
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Who’s it for?'), findsOneWidget);
      expect(find.text('Private surprise'), findsOneWidget);
      await tester.tap(find.text('Save gift idea'));
      await tester.pumpAndSettle();
      expect(find.text('1 thing left to do'), findsOneWidget);
      expect(find.widgetWithText(CheckboxListTile, 'New gift'), findsOneWidget);
      expect((await database.loadRecords(RecordKind.gifts)).length, 2);
    },
  );

  testWidgets(
    'making a shared gift private explains the sync and history effects',
    (tester) async {
      final database = AppDatabase.withExecutor(
        NativeDatabase.memory(),
        isHousehold: true,
      );
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        await database.saveRecord(RecordKind.gifts, {
          'title': 'Book tokens',
          'visibility': 'Household',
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
      // Tapping a gift opens its editor, like a shopping item.
      await tester.tap(find.text('Book tokens'));
      await tester.pumpAndSettle();
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Included in the next household sync.'), findsOneWidget);
      final household = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Household'),
      );
      await tester.ensureVisible(household);
      await tester.pumpAndSettle();
      await tester.tap(household);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Private surprise').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Earlier copies may remain in GitHub’s history.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('an upcoming occasion on Home opens its plan directly', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Family dinner',
        'date': dateValue(DateTime.now()),
        'recurrence': 'One-off',
      });
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Family dinner'));
    await tester.pumpAndSettle();
    expect(find.text('Tasks'), findsWidgets);
    expect(find.textContaining('starter checklist'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Today’s page'), findsOneWidget);
  });

  testWidgets('Home reflects checklist changes and counts this year’s gifts', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      final due = DateUtils.addDaysToDate(DateTime.now(), 30);
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Christmas',
        'date': dateValue(due),
        'recurrence': 'Yearly',
        'occasionOccurrence': '1',
        'tasks': '[{"title":"Send cards","done":false}]',
      });
      final occasion = (await database.loadRecords(
        RecordKind.occasions,
      )).single;
      for (final (title, occurrence, status) in [
        ('Last year’s game', '0', 'To buy'),
        ('New cookbook', '1', 'Bought'),
        ('Sketchbook', '1', 'To buy'),
      ]) {
        await database.saveRecord(RecordKind.gifts, {
          'title': title,
          'occasionId': '${occasion.id}',
          'occasionOccurrence': occurrence,
          'status': status,
        });
      }
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 gifts bought'), findsOneWidget);
    expect(find.text('1 of 3 ticked off'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is LinearProgressIndicator &&
                  widget.semanticsLabel == 'Plan progress, 1 of 3 done',
            ),
          )
          .value,
      closeTo(1 / 3, .001),
    );
    await tester.tap(find.text('Christmas'));
    await tester.pumpAndSettle();
    expect(find.text('2 things left to do'), findsOneWidget);
    final task = find.widgetWithText(CheckboxListTile, 'Send cards');
    await tester.ensureVisible(task);
    await tester.pumpAndSettle();
    await tester.tap(task);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 gifts bought'), findsOneWidget);
    expect(find.text('2 of 3 ticked off'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is LinearProgressIndicator &&
                  widget.semanticsLabel == 'Plan progress, 2 of 3 done',
            ),
          )
          .value,
      closeTo(2 / 3, .001),
    );
  });

  testWidgets(
    'Home opens this year’s birthday checklist and counts its gifts',
    (tester) async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        final today = DateTime.now();
        final birthday = DateUtils.addDaysToDate(today, 53);
        await database.saveRecord(RecordKind.people, {
          'title': 'Emma',
          'date': dateValue(DateTime(1992, birthday.month, birthday.day)),
          'interests': 'Gardening',
        });
        await database.saveRecord(RecordKind.people, {'title': 'James'});
        final emma = (await database.loadRecords(RecordKind.people)).first;
        await database.saveRecord(RecordKind.gifts, {
          'title': 'Last year’s flowers',
          'personId': '${emma.id}',
          'birthdayGiftYear': '${birthday.year - 1}',
          'status': 'Given',
        });
        await database.saveRecord(RecordKind.gifts, {
          'title': 'Unassigned gift idea',
          'personId': '${emma.id}',
          'status': 'Idea',
        });
        await database.saveRecord(RecordKind.occasions, {
          'title': 'Our Anniversary',
          'date': dateValue(DateUtils.addDaysToDate(today, 87)),
          'lead': '7 days before',
          'recurrence': 'Yearly',
        });
        await database.saveRecord(RecordKind.occasions, {
          'title': 'A later occasion',
          'date': dateValue(DateUtils.addDaysToDate(today, 91)),
          'lead': '7 days before',
          'recurrence': 'Yearly',
        });
      });
      await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
      await tester.pumpAndSettle();
      expect(find.text('Our Anniversary'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('A later occasion'), 220);
      expect(find.text('A later occasion'), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('Emma turns'), -220);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Emma turns'));
      await tester.pumpAndSettle();
      expect(find.text('Birthday plan'), findsOneWidget);
      expect(find.text('Tasks'), findsWidgets);
      expect(find.text('Unassigned gift idea'), findsNothing);
      await tester.tap(find.byTooltip('History'));
      await tester.pumpAndSettle();
      expect(find.text('Last year’s flowers'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await quickAdd(tester, 'task');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Post a card');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Post a card'), findsOneWidget);

      // Emma's saved idea is offered first.
      await quickAdd(tester, 'gift');
      await tester.pumpAndSettle();
      expect(find.text('Ideas for Emma'), findsOneWidget);
      expect(find.text('Unassigned gift idea'), findsOneWidget);
      await tester.tap(find.text('A new gift idea'));
      await tester.pumpAndSettle();
      expect(find.text('Private surprise'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Garden gloves');
      await tester.pump();
      await tester.tap(find.text('Save gift idea'));
      await tester.pumpAndSettle();
      expect(find.text('2 things left to do'), findsOneWidget);
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Garden gloves'));
      await tester.pumpAndSettle();
      expect(find.text('1 thing left to do'), findsOneWidget);

      await tester.tap(find.byTooltip('Person details'));
      await tester.pumpAndSettle();
      // The person button opens their page in People.
      expect(find.text('Interests: Gardening'), findsOneWidget);
      expect(find.text('James'), findsNothing);
      await tester.scrollUntilVisible(find.text('Garden gloves'), 200);
      await tester.ensureVisible(find.text('Garden gloves'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Garden gloves'));
      await tester.pumpAndSettle();
      expect(find.text('Gifts for Emma'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      expect(find.text('Gift bought'), findsOneWidget);
      expect(find.text('1 of 2 ticked off'), findsOneWidget);
    },
  );

  testWidgets(
    'Christmas opens a checklist with linked gifts and saves progress',
    (tester) async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        await database.saveRecord(RecordKind.occasions, {
          'title': 'Christmas',
          'date': dateValue(OccasionPreset.christmas.nextDate(DateTime.now())),
          'recurrence': 'Yearly',
        });
        final occasion = (await database.loadRecords(
          RecordKind.occasions,
        )).single;
        await database.saveRecord(RecordKind.gifts, {
          'title': 'Cookbook',
          'occasionId': occasion.id.toString(),
          'status': 'To buy',
          'person': 'Avery',
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          home: PlanningPage(
            database: database,
            kind: RecordKind.occasions,
            title: 'Occasions',
            icon: Icons.event,
            tint: Colors.green,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 thing left to do'), findsOneWidget);
      await tester.tap(find.text('Christmas'));
      await tester.pumpAndSettle();
      expect(find.text('Tasks'), findsWidgets);
      expect(find.text('Cookbook'), findsOneWidget);
      await tester.tap(find.text('Add Christmas starter checklist'));
      await tester.pumpAndSettle();
      expect(find.text('9 things left to do'), findsOneWidget);
      expect(
        find.text('Get the Christmas tree down from storage'),
        findsOneWidget,
      );
      expect(find.text('Add Christmas starter checklist'), findsNothing);
      final task = find.widgetWithText(
        CheckboxListTile,
        'Plan the Christmas menu',
      );
      await tester.ensureVisible(task);
      await tester.pumpAndSettle();
      await tester.tap(task);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 500));
      await tester.pumpAndSettle();
      expect(find.text('8 things left to do'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('8 things left to do'), findsOneWidget);
      await tester.tap(find.text('Christmas'));
      await tester.pumpAndSettle();
      expect(find.text('8 things left to do'), findsOneWidget);

      await quickAdd(tester, 'gift');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Book tokens');
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Who’s it for?'), findsOneWidget);
      expect(find.text('Private surprise'), findsOneWidget);
      await tester.tap(find.text('Save gift idea'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 500));
      await tester.pumpAndSettle();
      expect(find.text('9 things left to do'), findsOneWidget);
      final gift = (await database.loadRecords(
        RecordKind.gifts,
      )).singleWhere((record) => record.fields['title'] == 'Book tokens');
      expect(gift.fields['occasion'], 'Christmas');
      expect(gift.fields['visibility'], 'Private surprise');
      final giftTile = find.widgetWithText(CheckboxListTile, 'Book tokens');
      await tester.scrollUntilVisible(
        giftTile,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(giftTile);
      await tester.pumpAndSettle();
      await tester.ensureVisible(giftTile);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(giftTile).value, isTrue);
      expect(find.text('Bought'), findsOneWidget);
      await tester.tap(giftTile);
      await tester.pumpAndSettle();
      await tester.ensureVisible(giftTile);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(giftTile).value, isFalse);
    },
  );

  testWidgets('the starter checklist is only offered with no tasks', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Our spooky party',
        'occasionArt': 'halloween',
        'date': dateValue(DateTime.now()),
        'recurrence': 'Yearly',
        'tasks': writeOccasionTasks([
          planTask('Ask neighbours about the street party'),
        ]),
      });
      await database.saveRecord(RecordKind.occasions, {
        'title': 'Pumpkin night',
        'occasionArt': 'halloween',
        'date': dateValue(DateTime.now()),
        'recurrence': 'Yearly',
      });
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Our spooky party'));
    await tester.pumpAndSettle();
    expect(find.textContaining('starter checklist'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pumpkin night'));
    await tester.pumpAndSettle();
    final starter = find.text('Add Halloween starter checklist');
    await tester.tap(starter);
    await tester.pumpAndSettle();
    expect(starter, findsNothing);
    expect(find.text('Get a pumpkin for carving'), findsOneWidget);
  });

  testWidgets('a person’s birthday starter applies to the upcoming birthday', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    final today = DateTime.now();
    final birthday = DateUtils.addDaysToDate(today, 18);
    await tester.runAsync(() async {
      await database.initialize();
      await database.saveRecord(RecordKind.people, {
        'title': 'Avery',
        'date': dateValue(DateTime(1994, birthday.month, birthday.day)),
        'birthdayTaskYear': '${birthday.year - 1}',
        'birthdayTasks': writeOccasionTasks([
          planTask('Order or bake a birthday cake', done: true),
        ]),
      });
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Avery turns'));
    await tester.pumpAndSettle();
    final starter = find.text('Add birthday starter checklist');
    await tester.tap(starter);
    await tester.pumpAndSettle();

    expect(starter, findsNothing);
    expect(find.text('5 things left to do'), findsOneWidget);
    final cake = find.widgetWithText(
      CheckboxListTile,
      'Order or bake a birthday cake',
    );
    expect(tester.widget<CheckboxListTile>(cake).value, isFalse);
    final person = (await database.loadRecords(RecordKind.people)).single;
    expect(person.fields['birthdayTaskYear'], '${birthday.year}');
    expect(readBirthdayTasks(person, birthday.year), hasLength(5));
  });
}
