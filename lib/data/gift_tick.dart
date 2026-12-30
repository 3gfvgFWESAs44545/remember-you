import 'app_database.dart';
import 'occasion_gift_people.dart';
import 'occasion_plans.dart';
import 'task_repeat.dart';

/// Marks a gift as bought, or puts it back to buy.
///
/// Buying someone's gift for an occasion ticks off the "Arrange and buy a
/// gift" task in Tasks too, so its reminders stop. Putting it back brings the
/// task back, unless they have another gift.
Future<void> tickGift(AppDatabase database, HouseholdRecord gift) async {
  final bought = isGiftOutstanding(gift);
  await database.saveRecord(
    RecordKind.gifts,
    {...gift.fields, 'status': bought ? 'Bought' : 'To buy'},
    id: gift.id,
    expected: gift.fields,
  );
  final occasion = (await database.loadRecords(
    RecordKind.occasions,
  )).where((record) => '${record.id}' == gift.fields['occasionId']).firstOrNull;
  if (occasion == null || !isCurrentOccasionGift(gift, occasion)) return;
  final entry =
      occasionGiftPeople(
            occasion,
            people: await database.loadPeopleToBuyFor(),
            gifts: await database.loadRecords(RecordKind.gifts),
            tasks: await database.loadRecords(RecordKind.tasks),
          )
          .where((entry) => '${entry.person.id}' == gift.fields['personId'])
          .firstOrNull;
  final task = entry?.task;
  if (entry == null || task == null || entry.taskDone == bought) return;
  if (!bought && entry.gifts.any((other) => !isGiftOutstanding(other))) return;
  await setTaskDone(database, task, bought);
}
