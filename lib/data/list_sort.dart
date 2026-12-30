/// How each list is sorted, and the order someone has dragged it into. Both
/// are kept on this phone.
library;

import 'dart:convert';

import 'app_database.dart';
import 'extra_tools.dart';

enum ListSort { aisle, due, own, who, name, newest }

/// The ways each list can be sorted. The first is how it starts out.
const listSorts = <AppList, List<ListSort>>{
  AppList.shopping: [ListSort.aisle, ListSort.own, ListSort.name],
  AppList.tasks: [
    ListSort.due,
    ListSort.own,
    ListSort.who,
    ListSort.name,
    ListSort.newest,
  ],
  AppList.lifeAdmin: [ListSort.due, ListSort.name],
  AppList.wishes: [ListSort.newest, ListSort.own, ListSort.name],
  AppList.recommendations: [
    ListSort.newest,
    ListSort.own,
    ListSort.who,
    ListSort.name,
  ],
};

/// Shopping and Tasks keep the keys they had before every list could be
/// sorted, so a choice made then still counts.
String listSortKey(AppList list) => switch (list) {
  AppList.shopping => 'shoppingView',
  AppList.tasks => 'tasksSort',
  AppList.lifeAdmin => 'lifeAdminSort',
  AppList.wishes => 'wishesSort',
  AppList.recommendations => 'recommendationsSort',
};

String _orderKey(AppList list) => '${list.name}Order';

/// The orders that hold record numbers, which change when a backup is
/// restored. Shopping's holds names.
final recordOrderKeys = {
  for (final list in [AppList.tasks, AppList.wishes, AppList.recommendations])
    _orderKey(list),
};

/// Moves a saved order on to the numbers a restore gives its records.
String renumberListOrder(String saved, int Function(int) renumber) =>
    jsonEncode([
      for (final id in readStringList(saved))
        if (int.tryParse(id) case final number?) '${renumber(number)}',
    ]);

/// A list of words kept in a setting, or none if it can't be read.
List<String> readStringList(String? saved) {
  if (saved == null) return const [];
  try {
    final decoded = jsonDecode(saved);
    return decoded is List ? decoded.whereType<String>().toList() : const [];
  } on FormatException {
    return const [];
  }
}

extension ListSorting on AppDatabase {
  Future<ListSort> readListSort(AppList list) async {
    final sorts = listSorts[list]!;
    final saved = await readSetting(listSortKey(list));
    // Shopping used to call one list without aisles "all".
    if (list == AppList.shopping && saved == 'all') return ListSort.name;
    return sorts.where((sort) => sort.name == saved).firstOrNull ?? sorts.first;
  }

  Future<void> writeListSort(AppList list, ListSort sort) => writeSetting(
    listSortKey(list),
    list == AppList.shopping && sort == ListSort.name ? 'all' : sort.name,
  );

  Future<List<String>> readListOrder(AppList list) async =>
      readStringList(await readSetting(_orderKey(list)));

  Future<void> writeListOrder(AppList list, List<String> order) =>
      writeSetting(_orderKey(list), jsonEncode(order));

  /// Puts [next] where [previous] is, such as when a repeating task comes
  /// back or a shopping item is renamed.
  Future<void> takeListPlace(AppList list, String previous, String next) async {
    final order = await readListOrder(list);
    if (previous == next || !order.contains(previous)) return;
    await writeListOrder(list, [
      for (final key in order)
        if (key == previous) ...[next, key] else if (key != next) key,
    ]);
  }
}

/// Shopping items are ordered by name, so one keeps its place when it's
/// bought and added again, or moves aisle.
String shoppingOrderKey(String name) => name.trim().toLowerCase();

/// [items] in the order they were dragged into. Anything added since comes
/// first, in the order given. An item with several keys, such as an
/// occasion's gift tasks, goes where the first of them was put.
List<T> inOwnOrder<T>(
  Iterable<T> items,
  List<String> order,
  List<String> Function(T item) keysOf,
) {
  final places = {for (final (index, key) in order.indexed) key: index};
  final sorted = [
    for (final (index, item) in items.indexed)
      (
        item: item,
        index: index,
        place: [
          for (final key in keysOf(item)) ?places[key],
        ].fold<int?>(null, (a, b) => a == null || b < a ? b : a),
      ),
  ];
  sorted.sort((a, b) {
    final place = (a.place ?? -1).compareTo(b.place ?? -1);
    return place == 0 ? a.index.compareTo(b.index) : place;
  });
  return [for (final entry in sorted) entry.item];
}

/// The order to save after dragging what's [shown]. Things that aren't on
/// screen, such as shopping already collected, keep their places around it.
/// Anything not in [known] has been deleted.
List<String> mergeListOrder({
  required List<String> saved,
  required List<String> shown,
  required Set<String> known,
}) {
  final showing = shown.toSet();
  final placed = saved.toSet();
  final next = shown.toSet().iterator;
  final merged = <String>[];
  // New things start at the top.
  final full = [
    for (final key in showing)
      if (!placed.contains(key)) key,
    ...placed,
  ];
  for (final key in full) {
    if (showing.contains(key)) {
      next.moveNext();
      merged.add(next.current);
    } else if (known.contains(key)) {
      merged.add(key);
    }
  }
  return merged;
}
