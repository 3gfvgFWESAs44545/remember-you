import 'package:material_ui/material_ui.dart';

import '../../app/list_menu.dart';
import '../../app/painted_tile.dart';
import '../../data/app_database.dart';
import '../../data/extra_tools.dart';
import '../../data/list_sort.dart';
import '../../log_error.dart';
import '../settings/more_page.dart' show appListArt;
import 'list_copy.dart';
import 'list_order_page.dart';
import 'list_platform.dart';
import 'print_list_page.dart';
import 'send_list_sheet.dart';

/// "Shopping options", for a list's ⋯ button and the menu it opens.
String listOptionsLabel(AppList list) => '${_name(list)} options';

String _name(AppList list) => switch (list) {
  AppList.tasks => 'Task',
  AppList.recommendations => 'Recommendation',
  _ => list.label,
};

String listSortLabel(AppList list, ListSort sort) => switch (sort) {
  ListSort.aisle => 'By aisle',
  ListSort.due => 'Due date',
  ListSort.own => 'My own order',
  ListSort.who when list == AppList.recommendations => 'Who recommended it',
  ListSort.who => 'Who’s doing it',
  ListSort.name => 'A to Z',
  ListSort.newest => 'Newest first',
};

String _sortDetail(AppList list, ListSort sort) => switch (sort) {
  ListSort.aisle => 'In the order you walk round the shop',
  ListSort.due => 'Soonest first',
  ListSort.own => 'Drag them where you want them',
  ListSort.who when list == AppList.recommendations => 'Grouped by friend',
  ListSort.who => 'You first, then everyone else',
  ListSort.name => 'By name',
  ListSort.newest => 'Last added at the top',
};

/// Opens a list's ⋯ menu, which holds everything there is to do with the
/// whole list, down to its settings. Returns once it's all done, so the list
/// can load again.
Future<void> showListOptions(
  BuildContext context, {
  required AppDatabase database,
  required AppList list,
  required ListSort sort,

  /// What's on the list now, to send or print.
  required ListCopy copy,

  /// The rows to drag, and the keys of everything that could be on the list.
  List<OrderEntry> order = const [],
  Set<String> known = const {},

  /// Whether there's anyone else to sort by.
  bool people = true,

  /// Narrows the list, such as to one category.
  ({String detail, Future<void> Function() pick})? show,
  List<ListMenuAction> extra = const [],
  ({String detail, Future<void> Function() open})? settings,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  void say(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> pickSort() async {
    final picked = await pickFromList<ListSort>(
      context,
      title: 'Sort by',
      detail: database.isHousehold ? 'Only changes it on your phone' : '',
      selected: sort,
      choices: [
        for (final sort in listSorts[list]!)
          if (sort != ListSort.who || people)
            (
              value: sort,
              label: listSortLabel(list, sort),
              detail: _sortDetail(list, sort),
            ),
      ],
    );
    if (picked == null) return;
    try {
      await database.writeListSort(list, picked.value);
      if (picked.value != ListSort.own || order.isEmpty) return;
      Future<void> save(List<String> shown) async => database.writeListOrder(
        list,
        mergeListOrder(
          saved: await database.readListOrder(list),
          shown: shown,
          known: known,
        ),
      );
      final entries = inOwnOrder(
        order,
        await database.readListOrder(list),
        (entry) => entry.keys,
      );
      // Starts from how the list looks now, even if nothing is moved.
      await save([for (final entry in entries) ...entry.keys]);
      await navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => ListOrderPage(entries: entries, onMoved: save),
        ),
      );
    } catch (error, stack) {
      logError(error, stack);
      say('Could not sort the list. Try again.');
    }
  }

  Future<void> pin() async {
    try {
      final asked = await ListPlatform.addToHomeScreen(
        list,
        icon: await paintedHomeScreenIcon(appListArt(list)),
      );
      if (!asked) say('Your home screen doesn’t take icons from apps.');
    } catch (error, stack) {
      logError(error, stack);
      say('Could not add it to your home screen.');
    }
  }

  await showListMenu(
    context,
    title: listOptionsLabel(list),
    actions: [
      if (show != null)
        (art: 'menu-show', label: 'Show', detail: show.detail, run: show.pick),
      (
        art: 'menu-sort',
        label: 'Sort by',
        detail: listSortLabel(list, sort),
        run: pickSort,
      ),
      ...extra,
      if (!copy.isEmpty)
        (
          art: 'menu-send',
          label: 'Send a copy',
          detail: ListPlatform.supported
              ? 'By message, email and more'
              : 'Copy it into a message',
          run: () => showSendList(context, copy),
        ),
      if (!copy.isEmpty && ListPlatform.supported)
        (
          art: 'menu-print',
          label: 'Print or save as PDF',
          detail: 'With boxes to tick by hand',
          run: () => navigator.push<void>(
            MaterialPageRoute(builder: (_) => PrintListPage(list: copy)),
          ),
        ),
      if (ListPlatform.supported)
        (
          art: 'menu-home-screen',
          label: 'Add to home screen',
          detail: 'Opens straight to ${list.label}',
          run: pin,
        ),
      if (settings != null)
        (
          art: 'menu-settings',
          label: '${_name(list)} settings',
          detail: settings.detail,
          run: settings.open,
        ),
    ],
  );
}
