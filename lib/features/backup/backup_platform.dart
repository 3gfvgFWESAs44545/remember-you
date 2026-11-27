import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const backupChannel = MethodChannel('remember_you/backup');
bool get backupAvailable => defaultTargetPlatform == TargetPlatform.android;
bool get backupLocationAvailable => false;
bool get scheduledBackupAvailable => backupAvailable;
Future<({int days, int? lastSavedMs, bool failed})?>
scheduledBackupStatus() async {
  final values = await backupChannel.invokeMapMethod<String, Object?>(
    'scheduleStatus',
  );
  if (values == null) return null;
  return (
    days: values['days'] as int,
    lastSavedMs: values['lastSavedMs'] as int?,
    failed: values['failed'] == true,
  );
}

Future<bool> scheduleBackup(int days, String password) async =>
    await backupChannel.invokeMethod<bool>('schedule', {
      'days': days,
      'password': password,
    }) ??
    false;
Future<void> stopScheduledBackup() =>
    backupChannel.invokeMethod<void>('stopSchedule');

Future<String?> chooseBackup() =>
    backupChannel.invokeMethod<String>('openFile');

Future<String> encryptBackup(String data, String password) => backupChannel
    .invokeMethod<String>('encrypt', {'data': data, 'password': password})
    .then((value) => value!);

Future<bool> downloadBackup(String contents) => saveBackupToLocation(contents);

Future<bool> saveBackupToLocation(String contents) => backupChannel
    .invokeMethod<bool>('saveFile', contents)
    .then((value) => value ?? false);

Future<String> openBackup(String file, String password) => backupChannel
    .invokeMethod<String>('decrypt', {'data': file, 'password': password})
    .then((value) => value!);
