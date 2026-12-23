/// Who you buy for at an occasion: everyone whose person page has the
/// occasion ticked, such as Christmas, with their gifts for this year and
/// the automatic "Arrange and buy a gift" task People adds for them.
library;

import 'app_database.dart';
import 'milestones.dart';
import 'occasion_calendar.dart';
import 'occasion_plans.dart';

/// What a person's `giftOccasions` stores for [occasion]: the built-in key,
/// such as `christmas`, when its title is a built-in occasion's, otherwise
/// `occasion-<id>`. Null for a milestone, which isn't offered on people.
String? giftOccasionKey(HouseholdRecord occasion) {
  if (isMilestone(occasion.fields)) return null;
  String plain(String title) => title.trim().toLowerCase().replaceAll('’', "'");
  final title = plain(occasion.fields['title'] ?? '');
  if (title.isEmpty) return null;
  for (final preset in OccasionPreset.values) {
    if (plain(preset.title) == title) return preset.name;
  }
  return 'occasion-${occasion.id}';
}

/// Someone you buy for at an occasion, their gifts for its current year and
/// their automatic gift task for this date, if People added one.
typedef GiftPerson = ({
  HouseholdRecord person,
  List<HouseholdRecord> gifts,
  HouseholdRecord? task,
});

extension GiftPersonStatus on GiftPerson {
  /// The automatic gift task is ticked off.
  bool get taskDone => task?.fields['complete'] == 'yes';

  /// A gift is bought or given, or the gift task is ticked off.
  bool get sorted => gifts.any((gift) => !isGiftOutstanding(gift)) || taskDone;

  /// No gift bought yet, whether or not there's an idea saved.
  bool get stillToBuyFor => !sorted;
}

/// Whether [task] is the automatic gift task for [person] at [occasion]'s
/// current date.
bool isOccasionGiftTask(
  HouseholdRecord task,
  HouseholdRecord person,
  HouseholdRecord occasion,
) {
  final key = giftOccasionKey(occasion);
  final date = DateTime.tryParse(occasion.fields['date'] ?? '');
  if (key == null || date == null) return false;
  return task.fields['autoGift'] == '${person.id}:$key:${dateValue(date)}';
}

/// Everyone with [occasion] ticked on their person page, by name, with
/// their gifts for its current year and their gift task.
List<GiftPerson> occasionGiftPeople(
  HouseholdRecord occasion, {
  required Iterable<HouseholdRecord> people,
  required Iterable<HouseholdRecord> gifts,
  required Iterable<HouseholdRecord> tasks,
}) {
  final key = giftOccasionKey(occasion);
  if (key == null) return const [];
  final current = gifts
      .where((gift) => isCurrentOccasionGift(gift, occasion))
      .toList();
  final result = [
    for (final person in people)
      if ((person.fields['title'] ?? '').trim().isNotEmpty &&
          (person.fields['giftOccasions'] ?? '')
              .split(',')
              .map((value) => value.trim())
              .contains(key))
        (
          person: person,
          gifts: [
            for (final gift in current)
              if (gift.fields['personId'] == '${person.id}') gift,
          ],
          task: tasks
              .where((task) => isOccasionGiftTask(task, person, occasion))
              .firstOrNull,
        ),
  ];
  result.sort(
    (a, b) => a.person.fields['title']!.toLowerCase().compareTo(
      b.person.fields['title']!.toLowerCase(),
    ),
  );
  return result;
}

/// An occasion's progress: its checklist, this year's gifts, and one more
/// thing to do for each person on its list who has no gift saved yet. That
/// one counts as done once their gift task is ticked off.
OccasionProgress occasionPlanProgress(
  HouseholdRecord occasion, {
  required Iterable<HouseholdRecord> people,
  required Iterable<HouseholdRecord> gifts,
  required Iterable<HouseholdRecord> tasks,
}) {
  final current = gifts
      .where((gift) => isCurrentOccasionGift(gift, occasion))
      .toList();
  final empty = occasionGiftPeople(
    occasion,
    people: people,
    gifts: current,
    tasks: tasks,
  ).where((entry) => entry.gifts.isEmpty);
  return occasionProgress(
    readOccasionTasks(occasion.fields['tasks']),
    gifts: current.length + empty.length,
    bought:
        current.where((gift) => !isGiftOutstanding(gift)).length +
        empty.where((entry) => entry.taskDone).length,
  );
}

/// What's left to buy at an occasion, such as "Still to buy for Sam and Alex",
/// so a reminder says what it's counting. A gift that isn't for anyone yet
/// goes by its own name when no one is left to buy for: "Still to buy:
/// Walking socks". Null when there's nothing left to buy.
String? occasionStillToBuy(
  HouseholdRecord occasion, {
  required Iterable<HouseholdRecord> people,
  required Iterable<HouseholdRecord> gifts,
  required Iterable<HouseholdRecord> tasks,
}) {
  final names = {
    for (final person in people)
      '${person.id}': (person.fields['title'] ?? '').trim(),
  };
  final current = gifts
      .where((gift) => isCurrentOccasionGift(gift, occasion))
      .toList();
  final who = <String>{};
  final what = <String>[];
  for (final gift in current.where(isGiftOutstanding)) {
    final name =
        names[gift.fields['personId']] ?? (gift.fields['person'] ?? '').trim();
    if (name.isNotEmpty) {
      who.add(name);
    } else {
      what.add((gift.fields['title'] ?? '').trim());
    }
  }
  for (final entry in occasionGiftPeople(
    occasion,
    people: people,
    gifts: current,
    tasks: tasks,
  )) {
    if (entry.gifts.isEmpty && !entry.taskDone) {
      who.add(entry.person.fields['title']!.trim());
    }
  }
  final left = who.isEmpty ? what : who.toList();
  if (left.isEmpty) return null;
  final list = switch (left) {
    [final only] => only,
    [final first, final second] => '$first and $second',
    [final first, final second, ...final rest] =>
      '$first, $second and ${rest.length} more',
    _ => '',
  };
  return who.isEmpty ? 'Still to buy: $list' : 'Still to buy for $list';
}
