import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/backup/backup_page.dart';
import 'package:remember_you/features/backup/backup_platform.dart';

void main() {
  testWidgets('Android backup schedules can be configured and turned off', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(backupChannel, null));
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(backupChannel, (call) async {
      calls.add(call);
      return call.method == 'schedule' ? true : null;
    });
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.pumpWidget(MaterialApp(home: BackupPage(database: database)));
    await tester.pumpAndSettle();
    final schedule = find.text('Scheduled backups');
    await tester.ensureVisible(schedule);
    await tester.tap(schedule);
    await tester.pumpAndSettle();
    expect(find.text('Every day'), findsOneWidget);
    expect(find.text('Weekly'), findsOneWidget);
    await tester.tap(find.text('Every 3 days'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Backup password'),
      'sample-only-password',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm password'),
      'sample-only-password',
    );
    await tester.tap(find.text('Choose folder'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'schedule');
    expect(calls.last.arguments['days'], 3);
    expect(find.text('Every 3 days'), findsOneWidget);
    await tester.tap(schedule);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turn off scheduled backups'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'stopSchedule');
  });
}
