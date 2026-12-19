import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/lists/optional_list_page.dart';
import 'package:remember_you/features/planning/occasion_plan_page.dart';
import 'package:remember_you/features/planning/reminder_messages.dart';
import 'package:remember_you/features/planning/reminder_notifications.dart';

void main() {
  group('reminder messages', () {
    test('birthdays say how long is left and what is still to do', () {
      final soon = reminderMessage(
        kind: RecordKind.people,
        name: 'Sam',
        daysToGo: 14,
        seed: 0,
        progress: (total: 3, left: 2, gifts: 2, bought: 1),
      );
      expect(soon.title, '🎁 Sam’s birthday is in 2 weeks');
      expect(soon.body, startsWith('1 of 2 gifts bought, 1 thing left'));

      final noGift = reminderMessage(
        kind: RecordKind.people,
        name: 'Sam',
        daysToGo: 1,
        seed: 0,
        progress: (total: 0, left: 0, gifts: 0, bought: 0),
      );
      expect(noGift.title, '🎈 Sam’s birthday is tomorrow');
      expect(noGift.body, contains('gift'));

      expect(
        reminderMessage(
          kind: RecordKind.people,
          name: 'Sam',
          daysToGo: 0,
          seed: 0,
        ).title,
        '🎂 It’s Sam’s birthday today!',
      );
    });

    test('occasions, renewals and tasks get their own voice', () {
      final ready = reminderMessage(
        kind: RecordKind.occasions,
        name: 'Christmas',
        daysToGo: 7,
        seed: 0,
        progress: (total: 2, left: 0, gifts: 1, bought: 1),
      );
      expect(ready.title, '🗓️ Christmas is in a week');
      expect(ready.body, contains('Everything’s ready'));
      expect(
        reminderMessage(
          kind: RecordKind.renewals,
          name: 'Car insurance',
          daysToGo: 0,
          seed: 0,
          provider: 'Acme',
        ).body,
        contains('with Acme'),
      );
      expect(
        reminderMessage(
          kind: RecordKind.tasks,
          name: 'Bins out',
          daysToGo: 0,
          seed: 0,
        ).title,
        '✅ Due today: Bins out',
      );
    });

    test('links survive the round trip and reject junk', () {
      const link = (
        kind: RecordKind.occasions,
        recordId: 42,
        workspace: 'owner/shared',
      );
      expect(decodeReminderLink(encodeReminderLink(link)), link);
      expect(decodeReminderLink('not json'), isNull);
      expect(
        decodeReminderLink('{"kind":"gifts","id":1,"workspace":"p"}'),
        isNull,
      );
      expect(decodeReminderLink(null), isNull);
    });
  });

  group('tapping a reminder', () {
    late ShoppingDatabase database;

    Future<void> openHome(WidgetTester tester) async {
      database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await tester.runAsync(() async {
        await database.initialize();
        await database.writeOptionalLists(OptionalList.values.toSet());
      });
      await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
      await tester.pumpAndSettle();
    }

    testWidgets('opens the exact occasion plan', (tester) async {
      await openHome(tester);
      late int id;
      await tester.runAsync(() async {
        await database.saveRecord(RecordKind.occasions, {
          'title': 'Shared dinner',
          'date': '${DateTime.now().year + 1}-12-15',
          'recurrence': 'One-off',
        });
        id = (await database.loadRecords(RecordKind.occasions)).single.id;
      });
      ReminderNotifications.handleTapPayload(
        encodeReminderLink((
          kind: RecordKind.occasions,
          recordId: id,
          workspace: 'personal',
        )),
      );
      await tester.pumpAndSettle();
      expect(find.byType(OccasionPlanPage), findsOneWidget);
      expect(find.text('Shared dinner'), findsWidgets);
    });

    testWidgets('scrolls to and marks the exact task', (tester) async {
      await openHome(tester);
      late int id;
      await tester.runAsync(() async {
        for (var index = 0; index < 12; index++) {
          await database.saveRecord(RecordKind.tasks, {
            'title': 'Chore $index',
          });
        }
        await database.saveRecord(RecordKind.tasks, {
          'title': 'Book the dog groomer',
          'date': '${DateTime.now().year + 1}-01-01',
        });
        id = (await database.loadRecords(RecordKind.tasks))
            .singleWhere(
              (task) => task.fields['title'] == 'Book the dog groomer',
            )
            .id;
      });
      ReminderNotifications.handleTapPayload(
        encodeReminderLink((
          kind: RecordKind.tasks,
          recordId: id,
          workspace: 'personal',
        )),
      );
      await tester.pumpAndSettle();
      expect(find.byType(OptionalListPage), findsOneWidget);
      final card = tester.widget<Card>(
        find.ancestor(
          of: find.text('Book the dog groomer'),
          matching: find.byType(Card),
        ),
      );
      expect((card.shape! as RoundedRectangleBorder).side.width, 2.5);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Card>(
              find.ancestor(
                of: find.text('Book the dog groomer'),
                matching: find.byType(Card),
              ),
            )
            .shape,
        isNull,
      );
    });

    testWidgets('explains a reminder from another workspace', (tester) async {
      await openHome(tester);
      ReminderNotifications.handleTapPayload(
        encodeReminderLink((
          kind: RecordKind.tasks,
          recordId: 1,
          workspace: 'owner/shared',
        )),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'That reminder is from a household. Open the household to see it.',
        ),
        findsOneWidget,
      );
      expect(find.byType(OptionalListPage), findsNothing);
    });
  });
}
