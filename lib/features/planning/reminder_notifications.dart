import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../../data/shopping_database.dart';
import 'birthday_dates.dart';

timezone.TZDateTime? reminderTime(
  RecordKind kind,
  Map<String, String> fields,
  timezone.TZDateTime now,
) {
  final date = DateTime.tryParse(fields['date'] ?? '');
  if (date == null || fields['complete'] == 'yes') return null;
  final zone = now.location;
  timezone.TZDateTime at(DateTime due, int lead) =>
      timezone.TZDateTime(zone, due.year, due.month, due.day - lead, 9);
  if (kind == RecordKind.people) {
    final birthday = nextBirthday(date, now);
    final nextAlert = at(birthday, 14);
    if (nextAlert.isAfter(now)) return nextAlert;
    return at(
      nextBirthday(
        date,
        DateTime(birthday.year, birthday.month, birthday.day + 1),
      ),
      14,
    );
  }
  final lead = int.tryParse((fields['lead'] ?? '').split(' ').first) ?? 0;
  final alert = at(date, lead);
  return alert.isAfter(now) ? alert : null;
}

class ReminderNotifications {
  ReminderNotifications(this.database);

  final ShoppingDatabase database;
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;
  Future<void> _scheduleUpdate = Future.value();

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _initialize() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('remember_you_notification'),
    );
    await _plugin.initialize(settings: settings);
    timezone_data.initializeTimeZones();
  }

  Future<void> _ensureInitialized() async {
    try {
      await (_initialization ??= _initialize());
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<bool> enabled() async =>
      supported && await database.readSetting('notifications') == 'enabled';

  Future<T> _updateSchedule<T>(Future<T> Function() action) {
    final result = _scheduleUpdate.then((_) => action());
    _scheduleUpdate = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<bool> setEnabled(bool value) => _updateSchedule(() async {
    if (!supported) return false;
    await _ensureInitialized();
    if (value) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (await android?.requestNotificationsPermission() != true) return false;
      await database.writeSetting('notifications', 'enabled');
      await _refresh();
    } else {
      await database.writeSetting('notifications', 'disabled');
      await _plugin.cancelAll();
    }
    return true;
  });

  Future<void> refresh() => _updateSchedule(_refresh);

  Future<void> _refresh() async {
    if (!await enabled()) return;
    await _ensureInitialized();
    final zone = timezone.getLocation(
      (await FlutterTimezone.getLocalTimezone()).identifier,
    );
    final now = timezone.TZDateTime.now(zone);
    final upcoming =
        <({int id, String title, timezone.TZDateTime at, RecordKind kind})>[];
    for (final kind in [
      RecordKind.people,
      RecordKind.occasions,
      RecordKind.renewals,
    ]) {
      for (final record in await database.loadRecords(kind)) {
        final fields = record.fields;
        final at = reminderTime(kind, fields, now);
        if (at == null) continue;
        upcoming.add((
          id: record.id,
          title: fields['title']!,
          at: at,
          kind: kind,
        ));
      }
    }
    upcoming.sort((left, right) => left.at.compareTo(right.at));
    final scheduled = upcoming.take(48).toList();
    final ids = scheduled.map((entry) => entry.id).toSet();
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (!ids.contains(pending.id)) await _plugin.cancel(id: pending.id);
    }
    for (final entry in scheduled) {
      await _plugin.zonedSchedule(
        id: entry.id,
        title: switch (entry.kind) {
          RecordKind.people => 'Birthday reminder',
          RecordKind.renewals => 'Life Admin reminder',
          _ => 'Occasion reminder',
        },
        body: entry.title,
        scheduledDate: entry.at,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'remember_you_reminders',
            'Remember You reminders',
            channelDescription:
                'Notifications for upcoming occasions and renewals',
            visibility: NotificationVisibility.private,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }
}
