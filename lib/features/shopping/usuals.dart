import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/list_menu.dart';
import '../../app/sheet.dart';
import '../../data/app_database.dart';
import '../../data/extra_tools.dart';
import '../../data/list_sort.dart';
import '../../log_error.dart';

/// The names of what someone buys most weeks, kept on this phone.
const shoppingUsualsKey = 'shoppingUsuals';

Future<Set<String>> loadUsuals(AppDatabase database) async =>
    readStringList(await database.readSetting(shoppingUsualsKey)).toSet();

Future<void> _saveUsuals(AppDatabase database, Set<String> names) =>
    database.writeSetting(shoppingUsualsKey, jsonEncode([...names]));

/// Keeps an item's place in the list's own order and in My usuals when its
/// name changes.
Future<void> renameShoppingItem(
  AppDatabase database,
  String from,
  String to,
) async {
  final previous = shoppingOrderKey(from);
  final next = shoppingOrderKey(to);
  if (previous == next) return;
  await database.takeListPlace(AppList.shopping, previous, next);
  final usuals = await loadUsuals(database);
  if (usuals.remove(previous)) {
    await _saveUsuals(database, usuals..add(next));
  }
}

/// Whether [name] is something you buy most weeks.
Future<void> setUsual(AppDatabase database, String name, bool usual) async {
  final usuals = await loadUsuals(database);
  final key = shoppingOrderKey(name);
  if (usual ? usuals.add(key) : usuals.remove(key)) {
    await _saveUsuals(database, usuals);
  }
}

/// One item for each name, choosing the one that's on the list when it's
/// saved in more than one aisle.
List<ShoppingItem> _oneEach(Iterable<ShoppingItem> items) {
  final byName = <String, ShoppingItem>{};
  for (final item in items) {
    final key = shoppingOrderKey(item.name);
    if (byName[key]?.checked ?? true) byName[key] = item;
  }
  return byName.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

String _amount(ShoppingItem item) =>
    item.quantity.isEmpty ? item.name : '${item.name} × ${item.quantity}';

/// Offers the usuals, and returns the ones to put back on the list. With none
/// picked yet, it starts by asking which they are.
Future<Set<int>?> pickUsuals(
  BuildContext context,
  AppDatabase database,
  List<ShoppingItem> items,
) async {
  final everything = _oneEach(items);
  while (true) {
    final names = await loadUsuals(database);
    final usuals = [
      for (final item in everything)
        if (names.contains(shoppingOrderKey(item.name))) item,
    ];
    if (!context.mounted) return null;
    if (usuals.isNotEmpty) {
      final picked = await showSheet<({bool edit, Set<int> ids})>(
        context,
        builder: (_) => _UsualsSheet(usuals: usuals),
      );
      if (picked == null) return null;
      if (!picked.edit) return picked.ids;
      if (!context.mounted) return null;
    }
    final chosen = await Navigator.of(context).push<Set<String>>(
      MaterialPageRoute(
        builder: (_) => EditUsualsPage(
          database: database,
          items: everything,
          usuals: names,
        ),
      ),
    );
    // Straight on to adding them, unless there's nothing to add.
    if (chosen == null || chosen.isEmpty || !context.mounted) return null;
  }
}

class _UsualsSheet extends StatefulWidget {
  const _UsualsSheet({required this.usuals});

  final List<ShoppingItem> usuals;

  @override
  State<_UsualsSheet> createState() => _UsualsSheetState();
}

class _UsualsSheetState extends State<_UsualsSheet> {
  late final _picked = {
    for (final item in widget.usuals)
      if (item.checked) item.id,
  };

  @override
  Widget build(BuildContext context) => ListSheet(
    title: 'Add my usuals',
    detail: 'Untick anything you don’t need this time',
    footer: Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () =>
                Navigator.pop(context, (edit: true, ids: const <int>{})),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            child: const Text('Edit usuals'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(
            onPressed: _picked.isEmpty
                ? null
                : () => Navigator.pop(context, (edit: false, ids: _picked)),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            child: Text(
              _picked.isEmpty
                  ? 'Add to the list'
                  : 'Add ${_picked.length} to the list',
            ),
          ),
        ),
      ],
    ),
    child: SettingsGroup(
      children: [
        for (final item in widget.usuals)
          CheckboxListTile(
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(_amount(item)),
            subtitle: Text(item.checked ? item.aisle : 'Already on your list'),
            value: !item.checked || _picked.contains(item.id),
            onChanged: !item.checked
                ? null
                : (on) => setState(
                    () => on == true
                        ? _picked.add(item.id)
                        : _picked.remove(item.id),
                  ),
          ),
      ],
    ),
  );
}

/// Picks the usuals out of everything that's been on the Shopping List. Each
/// tick is saved straight away.
class EditUsualsPage extends StatefulWidget {
  const EditUsualsPage({
    super.key,
    required this.database,
    required this.items,
    required this.usuals,
  });

  final AppDatabase database;
  final List<ShoppingItem> items;
  final Set<String> usuals;

  @override
  State<EditUsualsPage> createState() => _EditUsualsPageState();
}

class _EditUsualsPageState extends State<EditUsualsPage> {
  final _search = TextEditingController();
  late final _names = {...widget.usuals};
  Future<void> _saving = Future.value();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _set(ShoppingItem item, bool usual) {
    final name = shoppingOrderKey(item.name);
    setState(() => usual ? _names.add(name) : _names.remove(name));
    final names = {..._names};
    // One at a time, so the last tick is the one that's kept.
    _saving = _saving.then((_) async {
      try {
        await _saveUsuals(widget.database, names);
      } catch (error, stack) {
        logError(error, stack);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save your usuals.')),
        );
      }
    });
  }

  Future<void> _done() async {
    await _saving;
    if (mounted) Navigator.pop(context, _names);
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final matches = [
      for (final item in widget.items)
        if ('${item.name} ${item.aisle}'.toLowerCase().contains(query)) item,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('My usuals'),
        actions: [
          FilledButton(onPressed: _done, child: const Text('Done')),
          const SizedBox(width: 18),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
            children: [
              Text(
                widget.items.isEmpty
                    ? 'Add things to your Shopping List first, then pick the '
                          'ones you buy most weeks here.'
                    : 'Tick what you buy most weeks. You can then add them '
                          'all to your Shopping List together.',
                style: TextStyle(color: muted),
              ),
              if (widget.items.isNotEmpty) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Find an item',
                  ),
                ),
                const SizedBox(height: 14),
                if (matches.isEmpty)
                  const Text('No matching items')
                else
                  SettingsGroup(
                    children: [
                      for (final item in matches)
                        CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(item.name),
                          subtitle: Text(item.aisle),
                          value: _names.contains(shoppingOrderKey(item.name)),
                          onChanged: (on) => _set(item, on == true),
                        ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
