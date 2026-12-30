import 'dart:convert';

import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/home/home_page.dart';
import 'package:remember_you/features/occasions/planning_page.dart';

void main() {
  testWidgets('a Home renewal shortcut opens that record’s detail screen', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      final due = dateValue(DateTime.now());
      for (final title in ['Car insurance', 'Home insurance']) {
        await database.saveRecord(RecordKind.renewals, {
          'title': title,
          'date': due,
          'recurrence': 'Yearly',
          'provider': 'Example Cover',
        });
      }
    });
    await tester.pumpWidget(MaterialApp(home: HomePage(database: database)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Car insurance'));
    await tester.pumpAndSettle();
    expect(find.text('Mark as renewed'), findsOneWidget);
    expect(find.text('Current provider'), findsOneWidget);
    expect(find.text('Example Cover'), findsOneWidget);
    expect(find.text('Home insurance'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Today’s page'), findsOneWidget);
  });

  testWidgets('Life Admin separates upcoming and overdue renewals', (
    tester,
  ) async {
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(() async {
      await database.initialize();
      final today = DateUtils.dateOnly(DateTime.now());
      for (final (title, offset) in [
        ('MOT', -4),
        ('Car insurance', 20),
        ('Home insurance', 90),
      ]) {
        await database.saveRecord(RecordKind.renewals, {
          'title': title,
          'date': dateValue(DateUtils.addDaysToDate(today, offset)),
          'recurrence': 'Yearly',
          if (title == 'Car insurance')
            'history':
                '[{"date":"2025-12-01","due":"2026-12-01","provider":"Example Cover","cost":"£425","notes":"Annual payment"}]',
        });
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        home: PlanningPage(
          database: database,
          kind: RecordKind.renewals,
          title: 'Life Admin',
          icon: Icons.event_repeat,
          tint: Colors.blue,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 due in the next 60 days'), findsOneWidget);
    await tester.tap(find.byTooltip('Life Admin options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Due soon (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Car insurance'), findsOneWidget);
    expect(find.text('MOT'), findsNothing);
    expect(find.text('Home insurance'), findsNothing);
    await tester.tap(find.text('Car insurance'));
    await tester.pumpAndSettle();
    expect(find.text('Renewal history'), findsOneWidget);
    expect(find.text('Example Cover'), findsOneWidget);
    expect(find.text('£425'), findsOneWidget);
    expect(find.text('Annual payment'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Life Admin options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overdue (1)'));
    await tester.pumpAndSettle();
    expect(find.text('MOT'), findsOneWidget);
    expect(find.text('Car insurance'), findsNothing);
  });

  testWidgets(
    'overdue custom renewal keeps its draft and requires a future date',
    (tester) async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      final today = DateUtils.dateOnly(DateTime.now());
      await tester.runAsync(() async {
        await database.initialize();
        await database.saveRecord(RecordKind.renewals, {
          'title': 'Car insurance',
          'date': dateValue(DateUtils.addDaysToDate(today, -90)),
          'recurrence': 'Custom',
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          home: PlanningPage(
            database: database,
            kind: RecordKind.renewals,
            title: 'Life Admin',
            icon: Icons.event_repeat,
            tint: Colors.blue,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Car insurance'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Mark as renewed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as renewed'));
      await tester.pumpAndSettle();
      final provider = find.widgetWithText(TextFormField, 'Provider');
      await tester.enterText(provider, 'New provider');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter next due date'), findsOneWidget);
      expect(find.text('New provider'), findsOneWidget);
      final nextDue = find.widgetWithText(TextFormField, 'Next due date');
      await tester.ensureVisible(nextDue);
      await tester.tap(nextDue);
      await tester.pumpAndSettle();
      final picker = tester.widget<DatePickerDialog>(
        find.byType(DatePickerDialog),
      );
      expect(picker.firstDate, DateUtils.addDaysToDate(today, 1));
    },
  );

  testWidgets(
    'an overdue renewal keeps both sets of terms and schedules a future date',
    (tester) async {
      final database = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      final today = DateTime.now();
      final oldDue = dateValue(DateTime(today.year - 2, today.month, 1));
      final nextDue = dateValue(DateTime(today.year + 1, today.month, 1));
      await tester.runAsync(() async {
        await database.initialize();
        await database.saveRecord(RecordKind.renewals, {
          'title': 'Car insurance',
          'date': oldDue,
          'recurrence': 'Yearly',
          'lead': '30 days before',
          'provider': 'Example Cover',
          'cost': '£425',
          'reference': 'FIRST-123',
          'link': 'https://old.example/policy',
          'notes': 'Previous cover',
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          home: PlanningPage(
            database: database,
            kind: RecordKind.renewals,
            title: 'Life Admin',
            icon: Icons.event_repeat,
            tint: Colors.blue,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Car insurance'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Mark as renewed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as renewed'));
      await tester.pumpAndSettle();
      final date = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Next due date'),
      );
      expect(date.controller!.text, nextDue);

      for (final (label, value) in [
        ('Provider', 'Sample Cover'),
        ('Amount paid', '£389'),
        ('Reference', 'SECOND-456'),
        ('Link', 'https://new.example/policy'),
        ('Notes', 'New cover'),
      ]) {
        final field = find.widgetWithText(TextFormField, label);
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, value);
      }
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final saved = (await database.loadRecords(
        RecordKind.renewals,
      )).single.fields;
      expect(saved['date'], nextDue);
      expect(saved['provider'], 'Sample Cover');
      expect(saved['lead'], '30 days before');
      final history = jsonDecode(saved['history']!) as List;
      expect(history.first, containsPair('due', oldDue));
      expect(history.first, containsPair('nextDue', nextDue));
      expect(history.first, containsPair('reference', 'SECOND-456'));
      expect(history.first, containsPair('link', 'https://new.example/policy'));
      expect(history.last, containsPair('reference', 'FIRST-123'));
      expect(history.last, containsPair('link', 'https://old.example/policy'));
      expect(history.last, containsPair('notes', 'Previous cover'));
    },
  );
}
