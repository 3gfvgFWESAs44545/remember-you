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
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(backupChannel, null));
    final calls = <MethodCall>[];
    Map<String, Object?>? status;
    messenger.setMockMethodCallHandler(backupChannel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'schedule' => true,
        'scheduleStatus' => status,
        _ => null,
      };
    });
    final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.pumpWidget(MaterialApp(home: BackupPage(database: database)));
    await tester.pumpAndSettle();
    final schedule = find.widgetWithText(ListTile, 'Scheduled backups');
    await tester.ensureVisible(schedule);
    await tester.pumpAndSettle();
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
    expect(find.textContaining('Waiting for the first backup'), findsOneWidget);
    status = {'days': 3, 'lastSavedMs': 1795773600000, 'failed': true};
    await tester.pumpWidget(
      MaterialApp(
        home: BackupPage(key: const ValueKey('reopen'), database: database),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Last saved'), findsOneWidget);
    expect(find.textContaining('Latest backup failed'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(schedule)).removeCurrentSnackBar();
    await tester.ensureVisible(schedule);
    await tester.pumpAndSettle();
    await tester.tap(schedule);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turn off scheduled backups'));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'stopSchedule');
  });
}
