import '../../data/occasion_calendar.dart';
import '../../data/shopping_database.dart';
import '../planning/birthday_dates.dart';

/// Occasions someone can buy a person presents for.
enum GiftOccasion {
  birthday('Birthday', 'birthday'),
  christmas('Christmas', 'christmas'),
  easter('Easter', 'easter'),
  valentines('Valentine’s Day', 'valentines'),
  mothersDay('Mother’s Day', 'mothers-day'),
  fathersDay('Father’s Day', 'fathers-day');

  const GiftOccasion(this.label, this.iconKey);
  final String label;

  /// The occasion's icon in the notebook icon set.
  final String iconKey;

  /// The next date on or after [today], or null for a birthday that isn't saved.
  DateTime? next(Map<String, String> person, DateTime today) => switch (this) {
    birthday => switch (DateTime.tryParse(person['date'] ?? '')) {
      final date? => nextBirthday(date, today),
      null => null,
    },
    christmas => OccasionPreset.christmas.nextDate(today),
    easter => OccasionPreset.easter.nextDate(today),
    valentines => OccasionPreset.valentines.nextDate(today),
    mothersDay => OccasionPreset.mothersDay.nextDate(today),
    fathersDay => OccasionPreset.fathersDay.nextDate(today),
  };

  /// Says "a birthday gift for Emma" rather than "her birthday", because we
  /// don't know anyone's pronouns.
  String taskTitle(String name) => switch (this) {
    birthday => 'Arrange and buy a birthday gift for $name',
    easter => 'Arrange and buy an Easter gift for $name',
    _ => 'Arrange and buy a $label gift for $name',
  };

  static GiftOccasion? fromName(String name) =>
      values.where((occasion) => occasion.name == name).firstOrNull;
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

/// The occasions saved on a person, such as `birthday,christmas`.
Set<GiftOccasion> giftOccasionsOf(Map<String, String> person) => {
  for (final name in (person['giftOccasions'] ?? '').split(','))
    ?GiftOccasion.fromName(name.trim()),
};

String giftOccasionsValue(Iterable<GiftOccasion> occasions) => [
  for (final occasion in GiftOccasion.values)
    if (occasions.contains(occasion)) occasion.name,
].join(',');

const peopleAutoGiftTasksKey = 'peopleAutoGiftTasks';
const peopleGiftLeadDaysKey = 'peopleGiftLeadDays';
const peopleGiftDueDaysKey = 'peopleGiftDueDays';
const peopleGiftAssignKey = 'peopleGiftAssign';
const peopleDefaultOccasionsKey = 'peopleDefaultOccasions';
const _skippedGiftTasksKey = 'peopleSkippedGiftTasks';

/// Remembers a deleted automatic gift task so it isn't added again.
Future<void> skipGiftTask(ShoppingDatabase database, String key) async {
  final saved = await database.readSetting(_skippedGiftTasksKey) ?? '';
  final keys = {...saved.split('\n').where((k) => k.isNotEmpty), key};
  await database.writeSetting(_skippedGiftTasksKey, keys.join('\n'));
}

typedef PeoplePreferences = ({
  bool autoGiftTasks,
  int leadDays,
  int dueDays,
  bool assignToMe,
  Set<GiftOccasion> defaultOccasions,
});

Future<PeoplePreferences> loadPeoplePreferences(
  ShoppingDatabase database,
) async {
  final defaults = await database.readSetting(peopleDefaultOccasionsKey);
  return (
    autoGiftTasks: await database.readSetting(peopleAutoGiftTasksKey) != 'no',
    leadDays:
        int.tryParse(await database.readSetting(peopleGiftLeadDaysKey) ?? '') ??
        28,
    dueDays:
        int.tryParse(await database.readSetting(peopleGiftDueDaysKey) ?? '') ??
        5,
    assignToMe: await database.readSetting(peopleGiftAssignKey) != 'nobody',
    defaultOccasions: defaults == null
        ? {GiftOccasion.birthday, GiftOccasion.christmas}
        : giftOccasionsOf({'giftOccasions': defaults}),
  );
}

/// The key an automatic gift task carries, so each one is added only once.
String autoGiftKey(int personId, GiftOccasion occasion, DateTime date) =>
    '$personId:${occasion.name}:${dateValue(date)}';

/// The next automatic gift task for a person: when it is added and due.
({GiftOccasion occasion, DateTime date, DateTime addOn, DateTime due})?
nextGiftTask(
  Map<String, String> person,
  PeoplePreferences preferences,
  DateTime today,
) {
  ({GiftOccasion occasion, DateTime date, DateTime addOn, DateTime due})? best;
  for (final occasion in giftOccasionsOf(person)) {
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
  ShoppingDatabase database, {
  DateTime? now,
  String? login,
}) async {
  final preferences = await loadPeoplePreferences(database);
  if (!preferences.autoGiftTasks) return 0;
  login ??= database.sharedShopping
      ? await database.readSetting(householdLoginKey) ?? ''
      : '';
  final today = DateTime(
    (now ?? DateTime.now()).year,
    (now ?? DateTime.now()).month,
    (now ?? DateTime.now()).day,
  );
  final people = await database.loadRecords(RecordKind.people);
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
    for (final occasion in giftOccasionsOf(person.fields)) {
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
