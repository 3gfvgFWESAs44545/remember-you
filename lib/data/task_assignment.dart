/// Who a household's tasks can be given to, and which checklist tasks this
/// phone has already said are yours.
library;

import 'dart:convert';

import '../sync/household_sync.dart';
import 'app_database.dart';
import 'occasion_plans.dart';

/// Everyone in the household, by the name or login tasks are assigned to.
class HouseholdRoster {
  const HouseholdRoster({
    this.me = '',
    this.members = const [],
    this.names = const {},
  });

  /// Personal lists have nobody else to give a task to.
  static const none = HouseholdRoster();

  /// Whoever uses this phone, or empty until the first sync says.
  final String me;
  final List<String> members;

  /// The name on each member's page, by their lower-case name or login.
  final Map<String, String> names;

  bool isMe(String member) =>
      me.isNotEmpty && GitHubHouseholdSync.sameMember(member, me);

  /// Whether there's anyone else to share tasks out with.
  bool get canAssign => members.any((member) => !isMe(member));

  /// "Me", or the name to show for [member].
  String nameOf(String member) {
    if (isMe(member)) return 'Me';
    final name = names[member.trim().toLowerCase()] ?? '';
    return name.isEmpty ? member : name;
  }

  /// Everyone to choose from, with you first. Someone who has left the
  /// household stays while they're the one [assigned].
  List<String> choices([String assigned = '']) {
    final all = <String>[];
    for (final member in [me, ...members, assigned]) {
      if (member.isNotEmpty &&
          !all.any((it) => GitHubHouseholdSync.sameMember(it, member))) {
        all.add(member);
      }
    }
    return all;
  }
}

Future<HouseholdRoster> loadHouseholdRoster(AppDatabase database) async {
  if (!database.isHousehold) return HouseholdRoster.none;
  var members = const <String>[];
  try {
    final saved = jsonDecode(
      await database.readSetting(householdMembersKey) ?? '[]',
    );
    if (saved is List) members = saved.whereType<String>().toList();
  } on FormatException {
    // A later sync refreshes the list.
  }
  return HouseholdRoster(
    me: await database.readSetting(householdLoginKey) ?? '',
    members: members,
    names: await database.loadMemberNames(),
  );
}

/// The checklist tasks on [record]'s current plan that [login] is doing,
/// ticked off or not.
List<OccasionTask> planTasksFor(
  RecordKind kind,
  HouseholdRecord record,
  String login,
  DateTime now,
) {
  final fields = record.fields;
  if (login.isEmpty || fields['complete'] == 'yes') return const [];
  final tasks = switch (kind) {
    RecordKind.occasions ||
    RecordKind.renewals => readOccasionTasks(fields['tasks']),
    // A member's birthday plan never leaves the phone it's on.
    RecordKind.people when !isHouseholdMember(record) =>
      switch (birthdayPlanDate(record, now)?.year) {
        final int year => readBirthdayTasks(record, year),
        null => const <OccasionTask>[],
      },
    _ => const <OccasionTask>[],
  };
  return [
    for (final task in tasks)
      if (GitHubHouseholdSync.sameMember(task.assignedTo, login)) task,
  ];
}

/// Starts the setting that lists, for one record, the checklist tasks this
/// phone's owner knows are theirs. Its number follows.
const planTaskNoticePrefix = 'planTaskNotice.';

Set<String> readPlanTaskNotice(String? saved) {
  try {
    final decoded = jsonDecode(saved ?? '[]');
    return decoded is List ? decoded.whereType<String>().toSet() : {};
  } on FormatException {
    return {};
  }
}

/// Notes that whoever uses this phone just took [title] on themselves, so
/// they aren't told about it.
Future<void> notePlanTaskTaken(
  AppDatabase database,
  int recordId,
  String title,
) async {
  final key = '$planTaskNoticePrefix$recordId';
  final known = readPlanTaskNotice(await database.readSetting(key));
  if (known.add(title)) {
    await database.writeSetting(key, jsonEncode(known.toList()));
  }
}
