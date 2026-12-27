import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/app_database.dart';
import 'package:remember_you/features/backup/backup_page.dart';
import 'package:remember_you/features/backup/backup_platform.dart';
import 'package:remember_you/features/settings/backup_settings_page.dart';

void main() {
  testWidgets('Back up now records a successful Android save', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final database = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(database.close);
    await tester.runAsync(database.initialize);
    final messenger = tester.binding.defaultBinaryMessenger;
    var saves = 0;
    messenger.setMockMethodCallHandler(backupChannel, (call) async {
      return switch (call.method) {
        'scheduleStatus' => null,
        'encrypt' => 'encrypted-fixture',
        'saveFile' => ++saves == 1,
        _ => fail('Unexpected backup method: ${call.method}'),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(backupChannel, null));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => BackupSettingsPage(
            database: database,
            backupNow: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) =>
                    BackupPage(database: database, startBackup: true),
              ),
            ),
            openBackups: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No backup recorded'), findsOneWidget);
    await tester.tap(find.text('Back up now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    for (final field in ['Backup password', 'Confirm password']) {
      await tester.enterText(
        find.widgetWithText(TextFormField, field),
        'test-backup-password',
      );
    }
    await tester.tap(find.text('Choose file'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(find.text('Recent backup saved'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
  });
}
