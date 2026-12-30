import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../data/app_database.dart';
import 'aisle_editor_page.dart';
import 'shopping_aisles.dart';
import '../../log_error.dart';

/// Shopping's own settings: the aisles in walking order, and how the list
/// behaves while you shop.
class ShoppingSettingsPage extends StatefulWidget {
  const ShoppingSettingsPage({super.key, required this.database});

  final AppDatabase database;

  @override
  State<ShoppingSettingsPage> createState() => _ShoppingSettingsPageState();
}

class _ShoppingSettingsPageState extends State<ShoppingSettingsPage> {
  late var _loading = _load();
  List<ShoppingAisle> _aisles = [];
  Map<String, int> _counts = {};
  bool _byAisle = true;
  ShoppingTicked _ticked = ShoppingTicked.hide;
  bool _sounds = true;
  bool _saving = false;

  Future<void> _load() async {
    final items = await widget.database.loadItems();
    final preferences = await loadShoppingPreferences(
      widget.database,
      items: items,
    );
    if (!mounted) return;
    setState(() {
      _aisles = preferences.aisles;
      _byAisle = preferences.byAisle;
      _ticked = preferences.ticked;
      _sounds = preferences.sounds;
      _counts = {};
      for (final item in items.where((item) => !item.checked)) {
        final key = item.aisle.toLowerCase();
        _counts[key] = (_counts[key] ?? 0) + 1;
      }
    });
  }

  Future<void> _save(Future<void> Function() change) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await change();
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save shopping settings.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _loading = _load();
        });
      }
    }
  }

  Future<void> _saveAisles(List<ShoppingAisle> aisles) =>
      _save(() => saveShoppingAisles(widget.database, aisles));

  Future<void> _addAisle() async {
    final added = await _openAisleEditor(context, _aisles);
    if (added == null || !mounted) return;
    await _saveAisles([..._aisles, added]);
  }

  Future<void> _edit(ShoppingAisle aisle) async {
    final edited = await _openAisleEditor(context, _aisles, aisle: aisle);
    if (edited == null || edited == aisle || !mounted) return;
    await _save(() async {
      if (edited.name != aisle.name) {
        await widget.database.moveAisle(aisle.name, edited.name);
      }
      await saveShoppingAisles(widget.database, [
        for (final entry in _aisles) entry == aisle ? edited : entry,
      ]);
    });
  }

  Future<void> _toggleHidden(ShoppingAisle aisle) => _saveAisles([
    for (final entry in _aisles)
      if (entry == aisle)
        (
          name: aisle.name,
          hidden: !aisle.hidden,
          icon: aisle.icon,
          colour: aisle.colour,
        )
      else
        entry,
  ]);

  Future<void> _delete(ShoppingAisle aisle) async {
    final others = _aisles.where((entry) => entry != aisle).toList();
    final count = _counts[aisle.name.toLowerCase()] ?? 0;
    final hasItems = (await widget.database.loadItems()).any(
      (item) => item.aisle.toLowerCase() == aisle.name.toLowerCase(),
    );
    if (!mounted) return;
    if (hasItems && others.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Add another aisle first.')));
      return;
    }
    String? destination = hasItems ? others.first.name : null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text('Delete ${aisle.name}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hasItems
                    ? 'Its items, including ${count == 0 ? 'past ones' : '$count to get'}, move to another aisle.'
                    : 'Nothing is saved in this aisle.',
              ),
              if (hasItems) ...[
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: destination,
                  decoration: const InputDecoration(labelText: 'Move items to'),
                  items: [
                    for (final other in others)
                      DropdownMenuItem(
                        value: other.name,
                        child: Text(other.name),
                      ),
                  ],
                  onChanged: (value) => refresh(() => destination = value),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete aisle'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await _save(() async {
      if (destination case final target? when hasItems) {
        await widget.database.moveAisle(aisle.name, target);
      }
      await saveShoppingAisles(widget.database, others);
    });
  }

  Widget _aisleRow(int index) {
    final aisle = _aisles[index];
    final count = _counts[aisle.name.toLowerCase()] ?? 0;
    return Material(
      key: ValueKey(aisle.name.toLowerCase()),
      color: porcelain,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: index,
              child: Tooltip(
                message: 'Drag ${aisle.name} to reorder',
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(
                    Icons.drag_indicator,
                    color: washFor(const Color(0xff9a9fad)),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Opacity(
                opacity: aisle.hidden ? .6 : 1,
                child: Row(
                  children: [
                    AisleTile.of(aisle, size: 36),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        aisle.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (aisle.hidden)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: track,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Hidden',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: muted,
                  ),
                ),
              )
            else if (count > 0)
              Text('$count', style: TextStyle(color: muted)),
            PopupMenuButton<String>(
              tooltip: 'Edit ${aisle.name}',
              enabled: !_saving,
              icon: Icon(Icons.more_horiz, color: muted),
              onSelected: (action) => switch (action) {
                'edit' => _edit(aisle),
                'hide' => _toggleHidden(aisle),
                _ => _delete(aisle),
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: Text('Name, icon and colour'),
                ),
                PopupMenuItem(
                  value: 'hide',
                  child: Text(
                    aisle.hidden
                        ? 'Show when adding items'
                        : 'Hide when adding items',
                  ),
                ),
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _choice<T>({
    required String title,
    required Map<T, String> options,
    required T value,
    required ValueChanged<T> onChanged,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SegmentedButton<T>(
          showSelectedIcon: false,
          segments: [
            for (final option in options.entries)
              ButtonSegment(value: option.key, label: Text(option.value)),
          ],
          selected: {value},
          onSelectionChanged: _saving
              ? null
              : (selected) => onChanged(selected.single),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Shopping settings',
    children: [
      FutureBuilder(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return OutlinedButton(
              onPressed: () => setState(() {
                _loading = _load();
              }),
              child: const Text('Could not load settings. Retry'),
            );
          }
          if (snapshot.connectionState != ConnectionState.done &&
              _aisles.isEmpty) {
            return const LinearProgressIndicator();
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsLabel('Aisles'),
              Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Text(
                  'Drag to match your route round the shop. Hidden aisles keep their items but are left out when you add something new.',
                  style: TextStyle(fontSize: 13, color: muted),
                ),
              ),
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: _aisles.length,
                  onReorderItem: (oldIndex, newIndex) {
                    final next = [..._aisles];
                    next.insert(newIndex, next.removeAt(oldIndex));
                    setState(() => _aisles = next);
                    _saveAisles(next);
                  },
                  itemBuilder: (context, index) => _aisleRow(index),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _saving ? null : _addAisle,
                icon: const Icon(Icons.add),
                label: const Text('New aisle'),
              ),
              const SettingsLabel('On the list'),
              SettingsGroup(
                children: [
                  _choice(
                    title: 'Show items',
                    options: const {true: 'By aisle', false: 'All items'},
                    value: _byAisle,
                    onChanged: (value) => _save(
                      () => widget.database.writeSetting(
                        shoppingViewKey,
                        value ? 'aisle' : 'all',
                      ),
                    ),
                  ),
                  _choice(
                    title: 'Ticked-off items',
                    options: const {
                      ShoppingTicked.hide: 'Hide straight away',
                      ShoppingTicked.keep: 'Keep till I finish',
                    },
                    value: _ticked,
                    onChanged: (value) => _save(
                      () => widget.database.writeSetting(
                        shoppingTickedKey,
                        value.name,
                      ),
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Tick sounds'),
                    value: _sounds,
                    onChanged: _saving
                        ? null
                        : (value) => _save(
                            () => widget.database.writeSetting(
                              shoppingSoundsKey,
                              value ? 'yes' : 'no',
                            ),
                          ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ],
  );
}

Future<ShoppingAisle?> _openAisleEditor(
  BuildContext context,
  List<ShoppingAisle> aisles, {
  ShoppingAisle? aisle,
}) => Navigator.push<ShoppingAisle>(
  context,
  MaterialPageRoute(
    builder: (_) => AisleEditorPage(aisles: aisles, aisle: aisle),
  ),
);

/// Asks for a new aisle and adds it to the saved aisles.
Future<String?> addShoppingAisle(
  BuildContext context,
  AppDatabase database,
) async {
  final aisles = await loadShoppingAisles(database);
  if (!context.mounted) return null;
  final added = await _openAisleEditor(context, aisles);
  if (added == null) return null;
  await saveShoppingAisles(database, [...aisles, added]);
  return added.name;
}
