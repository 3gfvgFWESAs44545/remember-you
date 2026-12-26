/// The rules behind occasion and birthday plans: checklists, saved
/// history, which gifts belong to which year, and progress.
library;

import 'dart:convert';

import 'app_database.dart';
import 'birthday_dates.dart';

typedef OccasionTask = ({String title, bool done});

List<OccasionTask> readOccasionTasks(String? encoded) {
  final decoded = jsonDecode(encoded ?? '[]');
  if (decoded is! List) {
    throw const FormatException('Invalid occasion checklist');
  }
  return [
    for (final item in decoded)
      (title: item['title'] as String, done: item['done'] as bool),
  ];
}

String writeOccasionTasks(Iterable<OccasionTask> tasks) => jsonEncode([
  for (final task in tasks) {'title': task.title, 'done': task.done},
]);

/// A past year of a plan's checklist and notes, saved when the occasion moves
/// on. Both can still be changed from History.
typedef SavedPlan = ({
  int order,
  String date,
  List<OccasionTask> tasks,
  String notes,
});

List<SavedPlan> readPlanHistory(String? encoded) {
  final decoded = jsonDecode(encoded ?? '[]');
  if (decoded is! List) return const [];
  return [
    for (final item in decoded)
      if (item is Map)
        (
          order: (item['order'] as num).toInt(),
          date: (item['date'] as String?) ?? '',
          tasks: readOccasionTasks(jsonEncode(item['tasks'] ?? [])),
          notes: (item['notes'] as String?) ?? '',
        ),
  ];
}

/// Adds [entry] to the saved history, replacing any entry with its order.
String writePlanHistory(List<SavedPlan> history, SavedPlan entry) =>
    jsonEncode([
      for (final saved in [
        ...history.where((saved) => saved.order != entry.order),
        entry,
      ]..sort((a, b) => a.order.compareTo(b.order)))
        {
          'order': saved.order,
          'date': saved.date,
          'tasks': [
            for (final task in saved.tasks)
              {'title': task.title, 'done': task.done},
          ],
          if (saved.notes.isNotEmpty) 'notes': saved.notes,
        },
    ]);

bool isGiftOutstanding(HouseholdRecord gift) =>
    !{'Bought', 'Given'}.contains(gift.fields['status']);

int occasionOccurrence(Map<String, String> fields) =>
    int.tryParse(fields['occasionOccurrence'] ?? '') ?? 0;

bool isCurrentOccasionGift(HouseholdRecord gift, HouseholdRecord occasion) =>
    gift.fields['occasionId'] == occasion.id.toString() &&
    occasionOccurrence(gift.fields) == occasionOccurrence(occasion.fields);

Map<String, String> giftOccasionFields(HouseholdRecord occasion) => {
  'occasion': occasion.fields['title']!,
  'occasionId': occasion.id.toString(),
  'occasionOccurrence': occasionOccurrence(occasion.fields).toString(),
  if (occasion.fields['date'] case final String date) 'occasionDate': date,
};

DateTime? birthdayPlanDate(HouseholdRecord person, DateTime today) {
  final birthday = DateTime.tryParse(person.fields['date'] ?? '');
  return birthday == null ? null : nextBirthday(birthday, today);
}

List<OccasionTask> readBirthdayTasks(HouseholdRecord person, int year) =>
    person.fields['birthdayTaskYear'] == '$year'
    ? readOccasionTasks(person.fields['birthdayTasks'])
    : const [];

int? plannedBirthdayGiftYear(HouseholdRecord gift, int personId) =>
    gift.fields['personId'] == '$personId'
    ? int.tryParse(gift.fields['birthdayGiftYear'] ?? '')
    : null;

String occasionRemainingLabel(int left) =>
    '$left ${left == 1 ? 'thing' : 'things'} left to do';

typedef OccasionProgress = ({int total, int left, int gifts, int bought});

extension OccasionCompletion on OccasionProgress {
  double get completedFraction => total == 0 ? 0 : (total - left) / total;
}

OccasionProgress occasionProgress(
  List<OccasionTask> tasks, {
  required int gifts,
  required int bought,
}) => (
  total: tasks.length + gifts,
  left: tasks.where((task) => !task.done).length + gifts - bought,
  gifts: gifts,
  bought: bought,
);
