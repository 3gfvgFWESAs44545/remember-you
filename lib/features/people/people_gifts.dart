import '../../data/repeat_rule.dart';
import '../../data/occasion_calendar.dart';
import '../../data/app_database.dart';
import '../../data/birthday_dates.dart';
import '../../data/milestones.dart';
import '../occasions/occasion_art.dart';

/// Something you can buy a person presents for: their birthday, any built-in
/// occasion such as Christmas or Easter, or an occasion of your own from
/// Occasions. Every occasion comes from the one list in [OccasionPreset] or
/// from your saved occasions, so a new occasion only needs adding once.
final class GiftOccasion {
  const GiftOccasion._(this.key, this.label, this.iconKey, this._next);

  /// What a person's `giftOccasions` stores, such as `easter` or `occasion-12`.
  final String key;
  final String label;

  /// The occasion's icon in the notebook icon set.
  final String iconKey;

  final DateTime? Function(Map<String, String> person, DateTime today) _next;

  static final birthday = GiftOccasion._(
    'birthday',
    'Birthday',
    OccasionArt.birthday.iconKey,
    (person, today) => switch (DateTime.tryParse(person['date'] ?? '')) {
      final date? => nextBirthday(date, today),
      null => null,
    },
  );

  /// The built-in occasions, keyed by their [OccasionPreset] name.
  static final presets = [
    for (final preset in OccasionPreset.values)
      GiftOccasion._(
        preset.name,
        preset.title,
        OccasionArt.forTitle(preset.title).iconKey,
        (_, today) => preset.nextDate(today),
      ),
  ];

  /// The built-in [preset], such as Easter.
  static GiftOccasion of(OccasionPreset preset) => presets[preset.index];

  /// An occasion of your own from Occasions, such as an anniversary.
  factory GiftOccasion.saved(HouseholdRecord occasion) {
    final fields = occasion.fields;
    return GiftOccasion._(
      'occasion-${occasion.id}',
      (fields['title'] ?? '').trim(),
      OccasionArt.forRecord(fields).iconKey,
      (_, today) => nextOccasionDate(fields, today),
    );
  }

  /// The next date on or after [today], or null when there isn't one, such as
  /// a birthday that isn't saved or a one-off occasion that has passed.
  DateTime? next(Map<String, String> person, DateTime today) =>
      _next(person, today);

  /// Says "a birthday gift for Emma" rather than "her birthday", because we
  /// don't know anyone's pronouns.
  /// An occasion of your own, such as "Mum and Dad’s anniversary", reads
  /// "a gift for Emma: Mum and Dad’s anniversary", which suits any title.
  String taskTitle(String name) {
    if (key.startsWith('occasion-')) {
      return 'Arrange and buy a gift for $name: $label';
    }
    final what = this == birthday ? 'birthday' : label;
    final article = RegExp('^[AEIOUaeiou]').hasMatch(what) ? 'an' : 'a';
    return 'Arrange and buy $article $what gift for $name';
  }

  @override
  bool operator ==(Object other) => other is GiftOccasion && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// Every occasion you can tick for a person: Birthday, the built-in occasions,
/// then your own occasions that still have a date coming up. An occasion you
/// added from a built-in one, such as Christmas, isn't listed twice.
/// Milestones belong to their own people, so they aren't offered here.
List<GiftOccasion> giftOccasionChoices(
  Iterable<HouseholdRecord> savedOccasions, {
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  final day = DateTime(now.year, now.month, now.day);
  String plain(String title) => title.trim().toLowerCase().replaceAll('’', "'");
  final builtIn = {
    for (final preset in OccasionPreset.values) plain(preset.title),
  };
  final saved = [
    for (final record in savedOccasions)
      if ((record.fields['title'] ?? '').trim().isNotEmpty &&
          !isMilestone(record.fields) &&
          !builtIn.contains(plain(record.fields['title']!)) &&
          nextOccasionDate(record.fields, day) != null)
        GiftOccasion.saved(record),
  ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
  return [GiftOccasion.birthday, ...GiftOccasion.presets, ...saved];
}

Future<List<GiftOccasion>> loadGiftOccasionChoices(
  AppDatabase database, {
  DateTime? today,
}) async => giftOccasionChoices(
  await database.loadRecords(RecordKind.occasions),
  today: today,
);

/// When a saved occasion next happens on or after [today]. A repeating one
/// moves on a year (or to next Easter, and so on) until it's in the future.
DateTime? nextOccasionDate(Map<String, String> fields, DateTime today) {
  if (isMilestone(fields)) return nextMilestoneDate(fields, today);
  final saved = DateTime.tryParse(fields['date'] ?? '');
  if (saved == null) return null;
  final recurrence = fields['recurrence'] ?? 'Yearly';
  final repeats =
      recurrence == 'Yearly' ||
      OccasionPreset.calendarRules.containsKey(recurrence) ||
      TaskRepeat.parse(recurrence) != null;
  if (!repeats && fields['complete'] == 'yes') return null;
  var date = DateTime(saved.year, saved.month, saved.day);
  for (var periods = 1; date.isBefore(today); periods++) {
    if (!repeats) return null;
    date = advanceDate(saved, recurrence, periods: periods);
  }
  return date;
}

/// Groups for the People list, in the order they are shown.
const personGroups = ['Family', 'Friend', 'Partner', 'Work', 'Other'];

String personGroupHeading(String group) => switch (group) {
  'Family' => 'Family',
  'Friend' => 'Friends',
  'Partner' => 'Partner',
  'Work' => 'Work',
  _ => 'Everyone else',
};

/// The occasions saved on a person, such as `birthday,christmas`, in the
/// order of [choices]. One that no longer exists, such as a deleted occasion,
/// is left out.
Set<GiftOccasion> giftOccasionsOf(
  Map<String, String> person,
  List<GiftOccasion> choices,
) {
  final keys = {
    for (final key in (person['giftOccasions'] ?? '').split(','))
      if (key.trim().isNotEmpty) key.trim(),
  };
  return {
    for (final occasion in choices)
      if (keys.contains(occasion.key)) occasion,
  };
}

String giftOccasionsValue(Iterable<GiftOccasion> occasions) =>
    [for (final occasion in occasions) occasion.key].join(',');

const peopleAutoGiftTasksKey = 'peopleAutoGiftTasks';
const peopleGiftLeadDaysKey = 'peopleGiftLeadDays';
const peopleGiftDueDaysKey = 'peopleGiftDueDays';
const peopleGiftAssignKey = 'peopleGiftAssign';
const peopleDefaultOccasionsKey = 'peopleDefaultOccasions';
const _skippedGiftTasksKey = 'peopleSkippedGiftTasks';

/// Remembers a deleted automatic gift task so it isn't added again.
Future<void> skipGiftTask(AppDatabase database, String key) async {
  final saved = await database.readSetting(_skippedGiftTasksKey) ?? '';
  final keys = {...saved.split('\n').where((k) => k.isNotEmpty), key};
  await database.writeSetting(_skippedGiftTasksKey, keys.join('\n'));
}

typedef PeoplePreferences = ({
  /// Every occasion you can tick for a person, from [giftOccasionChoices].
  List<GiftOccasion> occasions,
  bool autoGiftTasks,
  int leadDays,
  int dueDays,
  bool assignToMe,
  Set<GiftOccasion> defaultOccasions,
});

Future<PeoplePreferences> loadPeoplePreferences(
  AppDatabase database, {
  DateTime? today,
}) async {
  final defaults = await database.readSetting(peopleDefaultOccasionsKey);
  final occasions = await loadGiftOccasionChoices(database, today: today);
  return (
    occasions: occasions,
    autoGiftTasks: await database.readSetting(peopleAutoGiftTasksKey) != 'no',
    leadDays:
        int.tryParse(await database.readSetting(peopleGiftLeadDaysKey) ?? '') ??
        28,
    dueDays:
        int.tryParse(await database.readSetting(peopleGiftDueDaysKey) ?? '') ??
        5,
    assignToMe: await database.readSetting(peopleGiftAssignKey) != 'nobody',
    defaultOccasions: defaults == null
        ? {GiftOccasion.birthday, GiftOccasion.of(OccasionPreset.christmas)}
        : giftOccasionsOf({'giftOccasions': defaults}, occasions),
  );
}

/// The key an automatic gift task carries, so each one is added only once.
String autoGiftKey(int personId, GiftOccasion occasion, DateTime date) =>
    '$personId:${occasion.key}:${dateValue(date)}';

/// The next automatic gift task for a person: when it is added and due.
({GiftOccasion occasion, DateTime date, DateTime addOn, DateTime due})?
nextGiftTask(
  Map<String, String> person,
  PeoplePreferences preferences,
  DateTime today,
) {
  ({GiftOccasion occasion, DateTime date, DateTime addOn, DateTime due})? best;
  for (final occasion in giftOccasionsOf(person, preferences.occasions)) {
    final date = occasion.next(person, today);
    if (date == null) continue;
    if (best == null || date.isBefore(best.date)) {
      best = (
        occasion: occasion,
        date: date,
        addOn: DateTime(date.year, date.month, date.day - preferences.leadDays),
        due: DateTime(date.year, date.month, date.day - preferences.dueDays),
      );
    }
  }
  return best;
}

/// Adds an "Arrange and buy a gift" task for each ticked occasion that is
/// within the lead time and doesn't have one yet. Returns how many it added.
Future<int> addDueGiftTasks(
  AppDatabase database, {
  DateTime? now,
  String? login,
}) async {
  final preferences = await loadPeoplePreferences(database, today: now);
  if (!preferences.autoGiftTasks) return 0;
  login ??= database.isHousehold
      ? await database.readSetting(householdLoginKey) ?? ''
      : '';
  final today = DateTime(
    (now ?? DateTime.now()).year,
    (now ?? DateTime.now()).month,
    (now ?? DateTime.now()).day,
  );
  final people = await database.loadPeopleToBuyFor();
  if (people.isEmpty) return 0;
  final tasks = await database.loadRecords(RecordKind.tasks);
  final existing = {
    for (final task in tasks) ?task.fields['autoGift'],
    ...(await database.readSetting(_skippedGiftTasksKey) ?? '').split('\n'),
  };
  var added = 0;
  for (final person in people) {
    final name = person.fields['title'] ?? '';
    if (name.isEmpty) continue;
    for (final occasion in giftOccasionsOf(
      person.fields,
      preferences.occasions,
    )) {
      final date = occasion.next(person.fields, today);
      if (date == null) continue;
      final addOn = DateTime(
        date.year,
        date.month,
        date.day - preferences.leadDays,
      );
      if (today.isBefore(addOn)) continue;
      final key = autoGiftKey(person.id, occasion, date);
      if (existing.contains(key)) continue;
      final due = DateTime(
        date.year,
        date.month,
        date.day - preferences.dueDays,
      );
      await database.saveRecord(RecordKind.tasks, {
        'title': occasion.taskTitle(name),
        'date': dateValue(due.isBefore(today) ? today : due),
        'personId': '${person.id}',
        'person': name,
        'occasion': occasion.label,
        'autoGift': key,
        'assignedTo': preferences.assignToMe ? login : '',
      });
      existing.add(key);
      added++;
    }
  }
  return added;
}
