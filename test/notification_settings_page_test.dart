import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/planning/notification_settings_page.dart';
import 'package:remember_you/features/planning/planning_page.dart';
import 'package:remember_you/features/planning/reminder_notifications.dart';

import 'support/quick_add.dart';

void main() {
  testWidgets('a person can save a birthday reminder override', (tester) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await database.initialize();
    await tester.pumpWidget(
      MaterialApp(
        home: PlanningPage(
          database: database,
          kind: RecordKind.people,
          title: 'People',
          icon: Icons.people,
          tint: Colors.blue,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await quickAdd(tester, 'here');
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Sam');
    final schedule = find.text('Reminder schedule');
    await tester.ensureVisible(schedule);
    await tester.pumpAndSettle();
    await tester.tap(schedule);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom days'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Days before'),
      '7, 2',
    );
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      (await database.loadRecords(
        RecordKind.people,
      )).single.fields['reminderStages'],
      '7,2',
    );
  });

  testWidgets('notification type stages save and can return to the default', (
    tester,
  ) async {
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await database.initialize();
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationSettingsPage(
          database: database,
          notifications: ReminderNotifications(database),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('MOT'), 160);
    await tester.tap(find.text('MOT'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, 'On the day'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await database.readSetting('reminderStages.mot'), '30,14,7,0');
    await tester.scrollUntilVisible(find.text('MOT'), 160);
    await tester.tap(find.text('MOT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset to default'));
    await tester.pumpAndSettle();
    expect(await database.readSetting('reminderStages.mot'), 'inherit');
  });
}
