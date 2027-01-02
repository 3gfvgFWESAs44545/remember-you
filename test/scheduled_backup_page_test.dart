import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/backup/backup_page.dart';
import 'package:remember_you/features/backup/backup_platform.dart';
import 'package:remember_you/features/home/home_page.dart';

void main() {
  testWidgets('restore during setup imports the Android picker payload', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    late final String payload;
    await tester.runAsync(() async {
      final source = AppDatabase.withExecutor(NativeDatabase.memory());
      try {
        await source.initialize();
        await source.addItem('Test bread', 'Bakery', '2', '');
        payload = await source.exportPersonalBackup();
      } finally {
        await source.close();
      }
    });
    final target = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(target.close);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(backupChannel, null));
    messenger.setMockMethodCallHandler(backupChannel, (call) async {
      switch (call.method) {
        case 'openFile':
          return 'test-encrypted-file';
        case 'decrypt':
          expect(call.arguments['data'], 'test-encrypted-file');
          if (call.arguments['password'] != 'sample-only-password') {
            throw PlatformException(code: 'backup_failed');
          }
          return payload;
        default:
          fail('Unexpected Android backup method: ${call.method}');
      }
    });
    bool? restored;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              restored = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) =>
                      BackupPage(database: target, restoreOnly: true),
                ),
              );
            },
            child: const Text('Restore data'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Restore data'));
    await tester.pumpAndSettle();
    Future<void> submit(String password) async {
      await tester.tap(find.text('Restore from a backup'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Backup password'),
        password,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Restore'));
      await tester.pumpAndSettle();
    }

    await submit('wrong-password');
    await tester.pump(const Duration(seconds: 10));
    expect(find.textContaining('Check the file and password.'), findsOneWidget);
    expect(restored, isNull);
    await submit('sample-only-password');
    expect(restored, isTrue);
    final restoredItem = (await target.loadItems()).single;
    expect(restoredItem.name, 'Test bread');
    expect(restoredItem.aisle, 'Bakery');
  });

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
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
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

  testWidgets('restoring from Settings goes back to Home and says so', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late final String payload;
    final target = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(target.close);
    await tester.runAsync(() async {
      final source = AppDatabase.withExecutor(NativeDatabase.memory());
      await source.initialize();
      await source.addItem('Test bread', 'Bakery', '2', '');
      payload = await source.exportPersonalBackup();
      await source.close();
      await target.initialize();
    });
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(backupChannel, null));
    messenger.setMockMethodCallHandler(
      backupChannel,
      (call) async => switch (call.method) {
        'openFile' => 'test-encrypted-file',
        'decrypt' => payload,
        _ => null,
      },
    );
    var reloaded = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: HomePage(database: target, onRestored: () => reloaded++),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    for (final label in [
      'Backup',
      'Backup and restore',
      'Restore from a backup',
    ]) {
      await tester.ensureVisible(find.text(label).last);
      await tester.pump();
      await tester.tap(find.text(label).last);
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }
    await tester.enterText(find.byType(EditableText), 'sample-only-password');
    await tester.tap(find.text('Restore').last);
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Your backup is restored.'), findsOneWidget);
    expect(find.text('Your lists'), findsOneWidget);
    expect(find.text('1 to get'), findsOneWidget);
    expect(reloaded, 1);
  });
}
