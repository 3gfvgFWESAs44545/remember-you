import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../../app/festive_art.dart';
import '../../data/app_database.dart';
import '../../data/keep_in_touch.dart';
import '../../data/optional_list_dates.dart';
import '../../data/reminder_snooze.dart';
import '../../data/birthday_dates.dart';
import '../../data/milestones.dart';
import 'reminder_actions.dart';
import 'reminder_messages.dart';
import 'reminder_rules.dart';
import '../../log_error.dart';
import '../occasions/occasion_art.dart';
import '../../data/occasion_gift_people.dart';
import '../../data/occasion_plans.dart';
import '../../data/occasion_rollover.dart';
import '../../data/task_assignment.dart';

export 'reminder_messages.dart' show ReminderLink;

List<timezone.TZDateTime> stagedReminderTimes(
  RecordKind kind,
  Map<String, String> fields,
  timezone.TZDateTime now,
  List<int> stages, {
  bool planComplete = false,
}) {
  final date = DateTime.tryParse(fields['date'] ?? '');
  if (date == null || fields['complete'] == 'yes' || stages.isEmpty) return [];
  List<timezone.TZDateTime> futureStages(DateTime due) => [
    for (final lead in stages)
      timezone.TZDateTime(now.location, due.year, due.month, due.day - lead, 9),
  ].where((at) => at.isAfter(now)).toList()..sort();

  // Birthdays and milestones come round every year by themselves, so once
  // this year's reminders have passed, next year's are booked.
  final yearly = switch (kind) {
    RecordKind.people => date,
    RecordKind.occasions when isMilestone(fields) => milestoneSince(fields),
    _ => null,
  };
  if (yearly == null) {
    return planComplete ? [] : futureStages(date);
  }
  final birthday = nextBirthday(yearly, now);
  final stagesThisYear = planComplete
      ? <timezone.TZDateTime>[]
      : futureStages(birthday);
  if (stagesThisYear.isNotEmpty) return stagesThisYear;
  return futureStages(
    nextBirthday(
      yearly,
      DateTime(birthday.year, birthday.month, birthday.day + 1),
    ),
  );
}

bool reminderPlanComplete(
  RecordKind kind,
  HouseholdRecord record,
  List<HouseholdRecord> gifts,
  DateTime today, {
  List<HouseholdRecord> people = const [],
  List<HouseholdRecord> tasks = const [],
}) {
  final progress = reminderPlanProgress(
    kind,
    record,
    gifts,
    today,
    people: people,
    tasks: tasks,
  );
  return progress.total > 0 && progress.left == 0;
}

/// [people] and [tasks] add everyone you buy for at an occasion who has no
/// gift saved yet, as an occasion's plan shows them.
OccasionProgress reminderPlanProgress(
  RecordKind kind,
  HouseholdRecord record,
  List<HouseholdRecord> gifts,
  DateTime today, {
  List<HouseholdRecord> people = const [],
  List<HouseholdRecord> tasks = const [],
}) {
  if (kind == RecordKind.occasions) {
    return occasionPlanProgress(
      record,
      people: people,
      gifts: gifts,
      tasks: tasks,
    );
  }
  final birthday = kind == RecordKind.people
      ? birthdayPlanDate(record, today)
      : null;
  final checklist = kind == RecordKind.people && birthday != null
      ? readBirthdayTasks(record, birthday.year)
      : const <OccasionTask>[];
  final planGifts = gifts.where(
    (gift) =>
        kind == RecordKind.people &&
        birthday != null &&
        plannedBirthdayGiftYear(gift, record.id) == birthday.year,
  );
  return occasionProgress(
    checklist,
    gifts: planGifts.length,
    bought: planGifts.where((gift) => !isGiftOutstanding(gift)).length,
  );
}

const _assignmentNoticePrefix = 'taskAssignmentNotice.';

typedef _Scheduled = ({
  int id,
  timezone.TZDateTime at,
  ReminderMessage message,
  ReminderLink link,
  RecordKind kind,

  /// Days until the date it's about, which decides the snooze buttons.
  int daysLeft,

  /// A gentle milestone, such as remembering someone, says Done in place of
  /// All sorted.
  bool gentle,

  /// The painted icon for its occasion, when Festive cards is on.
  String? icon,
});

/// The painted icon a birthday or occasion reminder shows, or null for the
/// ones that stay plain: Life Admin, remembering someone, and milestones
/// without a drawing.
String? reminderIcon(RecordKind kind, Map<String, String> fields) =>
    switch (kind) {
      RecordKind.people => FestiveLook.of('birthday').icon,
      RecordKind.occasions
          when !(isMilestone(fields) && milestoneGentle(fields)) =>
        FestiveLook.of(OccasionArt.forRecord(fields).iconKey).icon,
      _ => null,
    };

/// The Android picture for a painted icon. The files are made by
/// tool/notification_icons_test.dart.
String reminderIconResource(String icon) =>
    'festive_${icon.replaceAll('-', '_')}';

/// A reminder's title without its leading emoji, which the painted icon
/// stands in for. The ones that say time is running out stay.
String withoutLeadingEmoji(String title) =>
    title.startsWith('⏳') || title.startsWith('🚨')
    ? title
    : title.replaceFirst(RegExp(r'^[^\p{L}\p{N}\s]+\s+', unicode: true), '');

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
  ReminderNotifications(
    this.database, {
    AppDatabase? settingsDatabase,
    this.workspaceId = "household",
  }) : settingsDatabase = settingsDatabase ?? database;

  final AppDatabase database;
  final AppDatabase settingsDatabase;
  final String workspaceId;
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _initialization;
  static final _scheduleUpdates = Expando<Future<void>>();

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static final _taps = StreamController<ReminderLink>.broadcast();
  static bool _launchChecked = false;

  /// Reminders the person tapped while the app was open or in the background.
  static Stream<ReminderLink> get taps => _taps.stream;

  static void _onTap(NotificationResponse response) {
    // Other buttons are handled in the background by [handleReminderButton].
    final action = response.actionId;
    if (action != null && action != ReminderAction.renew.id) return;
    handleTapPayload(response.payload);
  }

  @visibleForTesting
  static void handleTapPayload(String? payload) {
    final link = decodeReminderLink(payload);
    if (link != null) _taps.add(link);
  }

  /// The reminder that opened the app from closed, once per app launch.
  Future<ReminderLink?> launchLink() async {
    if (!supported || _launchChecked) return null;
    _launchChecked = true;
    try {
      await _ensureInitialized();
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp != true) return null;
      return decodeReminderLink(launch!.notificationResponse?.payload);
    } catch (error, stack) {
      logError(error, stack);
      return null;
    }
  }

  static const _channel = "remember_you_reminders";
  static const _testNotificationId = 2147483647;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channel,
      'Remember You reminders',
      channelDescription: 'Notifications for upcoming occasions and renewals',
      visibility: NotificationVisibility.private,
    ),
  );

  /// A reminder with buttons to say it's done or put it off. A catch-up or
  /// task nudge clears itself just before next week's, so only one shows.
  static NotificationDetails _detailsWithButtons(
    RecordKind kind,
    int daysLeft, {
    bool gentle = false,
    String? icon,
  }) => NotificationDetails(
    android: AndroidNotificationDetails(
      _channel,
      'Remember You reminders',
      channelDescription: 'Notifications for upcoming occasions and renewals',
      visibility: NotificationVisibility.private,
      largeIcon: icon == null
          ? null
          : DrawableResourceAndroidBitmap(reminderIconResource(icon)),
      timeoutAfter: kind == RecordKind.catchUp || kind == RecordKind.tasks
          ? const Duration(days: 7, hours: -1).inMilliseconds
          : null,
      actions: [
        for (final (action, label) in reminderButtons(
          kind,
          daysLeft,
          gentle: gentle,
        ))
          AndroidNotificationAction(
            action.id,
            label,
            showsUserInterface: action == ReminderAction.renew,
          ),
      ],
    ),
  );

  static const _notesChannel = 'remember_you_button_notes';

  /// A quiet note after a catch-up button, which goes away by itself.
  static const _noteDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _notesChannel,
      'Reminder button notes',
      channelDescription: 'A quick note after you tap a reminder button',
      importance: Importance.low,
      priority: Priority.low,
      playSound: false,
      enableVibration: false,
      visibility: NotificationVisibility.private,
      timeoutAfter: 8000,
    ),
  );

  Future<void> _initialize() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('remember_you_notification'),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _onTap,
      onDidReceiveBackgroundNotificationResponse: handleReminderButton,
    );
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
      supported &&
      await settingsDatabase.readSetting('notifications') == 'enabled';

  Future<T> _updateSchedule<T>(Future<T> Function() action) {
    final previous = _scheduleUpdates[settingsDatabase] ?? Future<void>.value();
    final result = previous.then((_) => action());
    _scheduleUpdates[settingsDatabase] = result.then<void>(
      (_) {},
      onError: (Object _) {},
    );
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
      await settingsDatabase.writeSetting('notifications', 'enabled');
      await _refresh();
    } else {
      await settingsDatabase.writeSetting('notifications', 'disabled');
      await _plugin.cancelAll();
    }
    return true;
  });

  Future<void> refresh() => _updateSchedule(_refresh);

  Future<bool> showTestNotification() => _updateSchedule(() async {
    if (!supported) return false;
    await _ensureInitialized();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (await android?.requestNotificationsPermission() != true) return false;
    await _plugin.show(
      id: _testNotificationId,
      title: 'Remember You test notification',
      body: '🔔 Ding! Your phone is ready for reminders.',
      notificationDetails: _details,
    );
    return true;
  });

  Future<void> _refresh() async {
    if (!await enabled()) return;
    await _ensureInitialized();
    final zone = timezone.getLocation(
      (await FlutterTimezone.getLocalTimezone()).identifier,
    );
    final now = timezone.TZDateTime.now(zone);
    final upcoming = <_Scheduled>[];
    final festive = await loadFestiveCards(settingsDatabase);
    // Same time of day, even when the clocks change in between.
    timezone.TZDateTime weeksAfter(timezone.TZDateTime at, int weeks) =>
        timezone.TZDateTime(
          zone,
          at.year,
          at.month,
          at.day + 7 * weeks,
          at.hour,
          at.minute,
        );
    int daysBetween(DateTime from, DateTime to) => DateTime.utc(
      to.year,
      to.month,
      to.day,
    ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
    final visibleIds = <int>{};
    final assignments =
        <
          ({
            AppDatabase source,
            int id,
            String marker,
            String saved,
            ReminderMessage message,
            ReminderLink link,
          })
        >[];
    for (final source in {settingsDatabase, database}) {
      final workspace = source.isHousehold ? workspaceId : 'personal';
      try {
        await moveOccasionsOn(source, now: now);
      } catch (error, stack) {
        logError(error, stack);
      }
      final gifts = await source.loadRecords(RecordKind.gifts);
      final people = await source.loadPeopleToBuyFor();
      final tasks = await source.loadRecords(RecordKind.tasks);
      // In a household, your personal lists only remind you about what the
      // household doesn't have. You can't see or change them from there.
      final keptElsewhere = !source.isHousehold && database.isHousehold
          ? await source.recordsKeptBy(database)
          : const <int>{};
      final taskSettings = source.isHousehold
          ? await source.readSettings()
          : const <String, String>{};
      final login = taskSettings[householdLoginKey]?.toLowerCase();
      final planNotices = <String>{};
      for (final kind in [
        RecordKind.people,
        RecordKind.occasions,
        RecordKind.renewals,
      ]) {
        // Your own birthday isn't something to plan for.
        for (final record
            in kind == RecordKind.people
                ? people
                : await source.loadRecords(kind)) {
          if (keptElsewhere.contains(record.id)) continue;
          final fields = record.fields;
          // Checklist tasks someone in the household gave you.
          final yours = planTasksFor(kind, record, login ?? '', now);
          if (yours.isNotEmpty) {
            final marker = '$planTaskNoticePrefix${record.id}';
            planNotices.add(marker);
            final known = readPlanTaskNotice(taskSettings[marker]);
            final fresh = [
              for (final task in yours)
                if (!task.done && !known.contains(task.title)) task.title,
            ];
            final kept = [
              for (final task in yours)
                if (known.contains(task.title)) task.title,
            ];
            final noticeId = _stageId(
              '$workspace/assigned',
              record.id,
              timezone.TZDateTime(zone, 2000),
            );
            if (yours.any((task) => !task.done)) visibleIds.add(noticeId);
            if (fresh.isNotEmpty) {
              assignments.add((
                source: source,
                id: noticeId,
                marker: marker,
                saved: jsonEncode([...kept, ...fresh]),
                message: planTasksAssignedMessage(
                  fresh,
                  kind == RecordKind.people
                      ? '${fields['title']}’s birthday'
                      : fields['title']!,
                  record.id,
                ),
                link: (kind: kind, recordId: record.id, workspace: workspace),
              ));
            } else if (kept.length != known.length) {
              await source.writeSetting(marker, jsonEncode(kept));
            }
          }
          final milestone = kind == RecordKind.occasions && isMilestone(fields);
          final gentle = milestone && milestoneGentle(fields);
          final icon = festive ? reminderIcon(kind, fields) : null;
          final progress = reminderPlanProgress(
            kind,
            record,
            gifts,
            now,
            people: people,
            tasks: tasks,
          );
          final stillToBuy = kind == RecordKind.occasions
              ? occasionStillToBuy(
                  record,
                  people: people,
                  gifts: gifts,
                  tasks: tasks,
                )
              : null;
          final due = kind == RecordKind.people
              ? birthdayPlanDate(record, now)
              : milestone
              ? nextMilestoneDate(fields, now)
              : DateTime.tryParse(fields['date'] ?? '');
          final sorted = due != null && remindersSorted(fields, due);
          final complete = sorted || (progress.total > 0 && progress.left == 0);
          final chosen = await reminderStages(settingsDatabase, kind, fields);
          // With gifts or plan items still to sort, nudge again 3 days and
          // a day before, so the reminders get keener as the day gets close.
          final stages = chosen.isEmpty || kind == RecordKind.renewals || gentle
              ? chosen
              : {
                  ...chosen,
                  if (progress.left > 0) ...const [3, 1],
                }.toList();
          final open = due != null && !complete && fields['complete'] != 'yes';
          if (open) {
            for (final days in stages) {
              final at = timezone.TZDateTime(
                zone,
                due.year,
                due.month,
                due.day - days,
                9,
              );
              visibleIds.add(_stageId(workspace, record.id, at));
            }
          }
          // "Tomorrow", "Day before" and the like put the reminders off
          // until then, but never past the day itself.
          final snoozed = open ? remindAgainAt(fields, due) : null;
          if (snoozed != null) {
            // Keep it in the shade once it's shown, so its buttons work.
            final shown = timezone.TZDateTime.from(snoozed, zone);
            visibleIds.add(_stageId('$workspace/again', record.id, shown));
          }
          final again = snoozed != null && snoozed.isAfter(now)
              ? timezone.TZDateTime.from(snoozed, zone)
              : null;
          if (again != null) {
            final id = _stageId('$workspace/again', record.id, again);
            visibleIds.add(id);
            final daysToGo = daysBetween(again, due!);
            upcoming.add((
              id: id,
              at: again,
              kind: kind,
              daysLeft: daysToGo,
              gentle: gentle,
              icon: icon,
              message: reminderMessage(
                kind: kind,
                name: fields['title']!,
                daysToGo: daysToGo,
                seed: record.id + again.day + again.hour,
                progress: kind == RecordKind.renewals ? null : progress,
                stillToBuy: stillToBuy,
                provider: fields['provider'],
                milestone: milestone ? milestoneWords(fields, due) : null,
              ),
              link: (kind: kind, recordId: record.id, workspace: workspace),
            ));
          }
          for (final at in stagedReminderTimes(
            kind,
            fields,
            now,
            stages,
            planComplete: complete,
          )) {
            if (again != null && !at.isAfter(again)) continue;
            final dueDate = kind == RecordKind.people
                ? nextBirthday(DateTime.parse(fields['date']!), at)
                : milestone
                ? nextBirthday(milestoneSince(fields)!, at)
                : DateTime.parse(fields['date']!);
            final daysToGo = daysBetween(at, dueDate);
            upcoming.add((
              id: _stageId(workspace, record.id, at),
              at: at,
              kind: kind,
              daysLeft: daysToGo,
              gentle: gentle,
              icon: icon,
              message: reminderMessage(
                kind: kind,
                name: fields['title']!,
                daysToGo: daysToGo,
                seed: record.id + at.day,
                progress: kind == RecordKind.renewals ? null : progress,
                stillToBuy: stillToBuy,
                provider: fields['provider'],
                milestone: milestone ? milestoneWords(fields, dueDate) : null,
              ),
              link: (kind: kind, recordId: record.id, workspace: workspace),
            ));
          }
        }
      }
      // Forget notices for plans with nothing of yours left on them, and for
      // tasks that no longer exist.
      for (final key in taskSettings.keys) {
        if (key.startsWith(planTaskNoticePrefix) &&
            !planNotices.contains(key)) {
          await source.deleteSetting(key);
        }
      }
      final taskIds = {for (final task in tasks) '${task.id}'};
      for (final key in taskSettings.keys) {
        if (key.startsWith(_assignmentNoticePrefix) &&
            !taskIds.contains(key.substring(_assignmentNoticePrefix.length))) {
          await source.deleteSetting(key);
        }
      }
      for (final task in tasks) {
        if (keptElsewhere.contains(task.id)) continue;
        final fields = task.fields;
        final marker = '$_assignmentNoticePrefix${task.id}';
        if (!taskReminderApplies(
          fields,
          household: source.isHousehold,
          login: login,
        )) {
          if (fields['complete'] != 'yes' &&
              login != null &&
              login.isNotEmpty &&
              (taskSettings[marker] ?? '').isNotEmpty) {
            await source.writeSetting(marker, '');
          }
          continue;
        }
        if (source.isHousehold && login != null) {
          final noticeId = _stageId(
            '$workspace/assigned',
            task.id,
            timezone.TZDateTime(zone, 2000),
          );
          visibleIds.add(noticeId);
          if (taskSettings[marker] != login) {
            assignments.add((
              source: source,
              id: noticeId,
              marker: marker,
              saved: login,
              message: taskAssignedMessage(fields['title']!, task.id),
              link: (
                kind: RecordKind.tasks,
                recordId: task.id,
                workspace: workspace,
              ),
            ));
          }
        }
        final due = DateTime.tryParse(fields['date'] ?? '');
        if (due == null) continue;
        // On the day it's due, or when you asked to be reminded, then once
        // a week until it's ticked off. The next few weeks are booked so the
        // follow-ups come even if the app stays shut.
        final snoozed = remindAgainAt(fields, due);
        var at = snoozed != null && snoozed.isAfter(now)
            ? timezone.TZDateTime.from(snoozed, zone)
            : timezone.TZDateTime(zone, due.year, due.month, due.day, 9);
        String key(timezone.TZDateTime when) =>
            when == timezone.TZDateTime(zone, due.year, due.month, due.day, 9)
            ? workspace
            : '$workspace/again';
        while (!at.isAfter(now)) {
          // Keep the latest reminder in the shade so its buttons still work.
          visibleIds.add(_stageId(key(at), task.id, at));
          at = weeksAfter(at, 1);
        }
        for (var week = 0; week < 4; week++) {
          final when = weeksAfter(at, week);
          final id = _stageId(key(when), task.id, when);
          visibleIds.add(id);
          final daysToGo = daysBetween(when, due);
          upcoming.add((
            id: id,
            at: when,
            kind: RecordKind.tasks,
            daysLeft: daysToGo,
            gentle: false,
            icon: null,
            message: reminderMessage(
              kind: RecordKind.tasks,
              name: fields['title']!,
              daysToGo: daysToGo,
              seed: task.id + week,
            ),
            link: (
              kind: RecordKind.tasks,
              recordId: task.id,
              workspace: workspace,
            ),
          ));
        }
      }
      final keep = await source.loadKeepInTouch();
      final prefs = await loadKeepInTouchPreferences(source);
      if (keep.isNotEmpty && prefs.notify != KeepInTouchNotify.off) {
        final people = {
          for (final person in await source.loadRecords(RecordKind.people))
            person.id: person.fields['title']!,
        };
        timezone.TZDateTime at(DateTime day) =>
            timezone.TZDateTime(zone, day.year, day.month, day.day, prefs.hour);
        final today = DateTime(now.year, now.month, now.day);
        if (prefs.notify == KeepInTouchNotify.weekly) {
          // One round-up on the chosen day, naming everyone due by then.
          var day = today;
          while (day.weekday != prefs.weekday || !at(day).isAfter(now)) {
            day = DateTime(day.year, day.month, day.day + 1);
          }
          final due = [
            for (final entry in keep.entries)
              if (people[entry.key] case final name?)
                if (entry.value.nextNudge case final date?
                    when !date.isAfter(day))
                  name,
          ];
          if (due.isNotEmpty) {
            final id = _stageId(workspace, -1, day);
            visibleIds.add(id);
            upcoming.add((
              id: id,
              at: at(day),
              kind: RecordKind.catchUp,
              daysLeft: 0,
              gentle: false,
              icon: null,
              message: (
                title: due.length == 1
                    ? '👋 Time to catch up with ${due.single}'
                    : '👋 Time to catch up with ${due.length} people',
                body: due.length == 1
                    ? 'Tap to see when you last caught up.'
                    : '${due.take(due.length - 1).join(', ')} and '
                          '${due.last}. Tap to see who’s due.',
              ),
              link: (
                kind: RecordKind.catchUp,
                recordId: -1,
                workspace: workspace,
              ),
            ));
          }
        } else {
          for (final entry in keep.entries) {
            final name = people[entry.key];
            final start = entry.value.nextNudge;
            if (name == null || start == null) continue;
            final snoozed = entry.value.snoozedUntil;
            // On the day it's due, or the day you asked for, then once a week
            // until you log a catch-up or tap a button. The next few weeks
            // are booked so the follow-ups come even if the app stays shut.
            var day = start;
            while (!at(day).isAfter(now)) {
              final shown = _stageId(workspace, entry.value.record.id, day);
              // Keep the latest nudge in the shade so its buttons still work.
              visibleIds.add(shown);
              day = DateTime(day.year, day.month, day.day + 7);
            }
            for (var week = 0; week < 4; week++) {
              final when = DateTime(day.year, day.month, day.day + 7 * week);
              final id = _stageId(workspace, entry.value.record.id, when);
              visibleIds.add(id);
              upcoming.add((
                id: id,
                at: at(when),
                kind: RecordKind.catchUp,
                daysLeft: 0,
                gentle: false,
                icon: null,
                message: catchUpMessage(
                  person: name,
                  nudge: when == start
                      ? (start == snoozed
                            ? CatchUpNudge.snoozed
                            : CatchUpNudge.due)
                      : CatchUpNudge.again,
                  seed: entry.value.record.id + when.day + when.month,
                  today: when,
                  last: entry.value.lastEntry,
                ),
                link: (
                  kind: RecordKind.catchUp,
                  recordId: entry.key,
                  workspace: workspace,
                ),
              ));
            }
          }
        }
      }
    }
    upcoming.sort((left, right) {
      final byDate = left.at.compareTo(right.at);
      return byDate == 0 ? left.id.compareTo(right.id) : byDate;
    });
    final scheduled = upcoming.take(48).toList();
    final ids = scheduled.map((entry) => entry.id).toSet();
    final obsolete = <int>{};
    for (final pending in await _plugin.pendingNotificationRequests()) {
      if (!ids.contains(pending.id)) obsolete.add(pending.id);
    }
    final activeNotifications = await _plugin.getActiveNotifications();
    final activeIds = activeNotifications.map((notice) => notice.id).toSet();
    for (final active in activeNotifications) {
      final id = active.id;
      if (id != null &&
          id != _testNotificationId &&
          (active.channelId == _channel ||
              (active.channelId == null && id >= 100000000)) &&
          !visibleIds.contains(id)) {
        obsolete.add(id);
      }
    }
    for (final id in obsolete) {
      await _plugin.cancel(id: id);
    }
    for (final assignment in assignments) {
      await _plugin.show(
        id: assignment.id,
        title: assignment.message.title,
        body: assignment.message.body,
        notificationDetails: _details,
        payload: encodeReminderLink(assignment.link),
      );
      await assignment.source.writeSetting(assignment.marker, assignment.saved);
    }
    for (final entry in scheduled) {
      if (entry.kind == RecordKind.catchUp && activeIds.contains(entry.id)) {
        continue;
      }
      await _plugin.zonedSchedule(
        id: entry.id,
        title: entry.icon == null
            ? entry.message.title
            : withoutLeadingEmoji(entry.message.title),
        body: entry.message.body,
        scheduledDate: entry.at,
        notificationDetails: entry.link.recordId > 0
            ? _detailsWithButtons(
                entry.kind,
                entry.daysLeft,
                gentle: entry.gentle,
                icon: entry.icon,
              )
            : _details,
        payload: encodeReminderLink(entry.link),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  /// Shows what a reminder button did, for a few seconds.
  Future<void> showActionNote(
    ReminderLink link,
    ReminderMessage message,
  ) async {
    if (!supported) return;
    await _ensureInitialized();
    await _plugin.show(
      id: _stageId(
        '${link.workspace}/${link.kind.name}/note',
        link.recordId,
        DateTime(2000),
      ),
      title: message.title,
      body: message.body,
      notificationDetails: _noteDetails,
    );
  }

  int _stageId(String workspace, int recordId, DateTime at) {
    // A stage keeps its identity as other plans are added or completed.
    final key = '$workspace/$recordId/${at.year}-${at.month}-${at.day}';
    var hash = 2166136261;
    for (final part in key.codeUnits) {
      hash = ((hash ^ part) * 16777619) & 0xffffffff;
    }
    return 100000000 + hash % 1900000000;
  }
}
