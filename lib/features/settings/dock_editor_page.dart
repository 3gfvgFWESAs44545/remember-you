import 'dart:convert';

import 'package:flutter/material.dart';

import '../../data/shopping_database.dart';
import '../../data/extra_tools.dart';
import '../../app/design.dart';

enum DockDestination {
  home('Home', Icons.home_rounded, requiredOnDock: true),
  occasions('Occasions', Icons.event_outlined),
  add('Quick add', Icons.add_rounded, requiredOnDock: true),
  shopping('Shopping', Icons.shopping_basket_outlined),
  more('More', Icons.more_horiz_rounded, requiredOnDock: true),
  people('People', Icons.people_outline_rounded),
  gifts('Gift ideas', Icons.card_giftcard_outlined),
  lifeAdmin('Life Admin', Icons.event_repeat_outlined),
  recommendations(
    'Recommendations',
    Icons.movie_outlined,
    optionalList: OptionalList.recommendations,
  ),
  tasks('Tasks', Icons.checklist_rounded, optionalList: OptionalList.tasks),
  catchUp(
    'Catch Up',
    Icons.groups_outlined,
    optionalList: OptionalList.catchUp,
  ),
  wishes('Wish List', Icons.redeem_outlined, optionalList: OptionalList.wishes);

  const DockDestination(
    this.label,
    this.icon, {
    this.requiredOnDock = false,
    this.optionalList,
  });

  final String label;
  final IconData icon;
  final bool requiredOnDock;
  final OptionalList? optionalList;
}

const dockSize = 5;
const defaultDock = [
  DockDestination.home,
  DockDestination.occasions,
  DockDestination.add,
  DockDestination.people,
  DockDestination.more,
];

/// The restructure moved Birthdays and Lists onto the bar, so layouts saved
/// before it are left behind under the old key.
const dockSettingKey = 'navigationLayout';

List<DockDestination> availableDockDestinations(
  Set<OptionalList> optionalLists,
) => [
  for (final destination in DockDestination.values)
    if (destination.optionalList == null ||
        optionalLists.contains(destination.optionalList))
      destination,
];

Future<List<DockDestination>> loadDock(
  ShoppingDatabase database, {
  required Set<OptionalList> optionalLists,
}) async {
  final saved = await database.readSetting(dockSettingKey);
  final available = availableDockDestinations(optionalLists);
  List<String> names = const [];
  if (saved != null) {
    try {
      final decoded = jsonDecode(saved);
      if (decoded is List) names = decoded.whereType<String>().toList();
    } on FormatException {
      // Fall back to the default layout for invalid old settings.
    }
  }
  final destinations = <DockDestination>{
    for (final name in names)
      if (available.where((item) => item.name == name).firstOrNull
          case final item?)
        item,
    ...defaultDock,
  };
  final ordered = destinations.toList();
  for (final fixed
      in ordered.skip(dockSize).where((item) => item.requiredOnDock).toList()) {
    final replacement = ordered.lastIndexWhere(
      (item) => !item.requiredOnDock,
      dockSize - 1,
    );
    ordered[replacement] = fixed;
  }
  return ordered.take(dockSize).toList();
}

Future<void> saveDock(
  ShoppingDatabase database,
  List<DockDestination> layout,
) => database.writeSetting(
  dockSettingKey,
  jsonEncode(layout.map((destination) => destination.name).toList()),
);

class DockEditorPage extends StatefulWidget {
  const DockEditorPage({
    super.key,
    required this.layout,
    required this.optionalLists,
  });

  final List<DockDestination> layout;
  final Set<OptionalList> optionalLists;

  @override
  State<DockEditorPage> createState() => _DockEditorPageState();
}

class _DockEditorPageState extends State<DockEditorPage> {
  late var _order = <DockDestination>{
    ...widget.layout,
    ...availableDockDestinations(widget.optionalLists),
  }.toList();

  void _move(int from, int to) {
    setState(() {
      final moved = _order.removeAt(from);
      var destination = to > from ? to - 1 : to;
      if (moved.requiredOnDock && destination >= dockSize) {
        destination = dockSize - 1;
      }
      _order.insert(destination, moved);
      final displaced = _order
          .skip(dockSize)
          .where((item) => item.requiredOnDock)
          .firstOrNull;
      if (displaced != null) {
        final demoted = _order.lastIndexWhere(
          (item) => !item.requiredOnDock && item != moved,
          dockSize - 1,
        );
        _order.insert(dockSize, _order.removeAt(demoted));
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Bottom navigation'),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.pop(context, _order.take(dockSize).toList()),
          child: const Text('Save'),
        ),
      ],
    ),
    body: LandscapeBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
            buildDefaultDragHandles: false,
            header: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Drag tabs to change their order. The first five appear on the dock. Home, Quick add and More always stay on it.',
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'On the dock',
                    style: pageHeading.copyWith(fontSize: 22),
                  ),
                ],
              ),
            ),
            itemCount: _order.length,
            onReorder: _move,
            itemBuilder: (context, index) {
              final item = _order[index];
              return Column(
                key: ValueKey(item),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (index == dockSize)
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 8),
                      child: Text(
                        'Available tabs',
                        style: pageHeading.copyWith(fontSize: 22),
                      ),
                    ),
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: Icon(item.icon, color: sage),
                      title: Text(item.label),
                      trailing: ReorderableDragStartListener(
                        index: index,
                        child: Semantics(
                          label: 'Drag ${item.label}',
                          child: const Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(Icons.drag_handle_rounded),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
