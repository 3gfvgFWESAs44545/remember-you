import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../data/shopping_database.dart';
import 'shopping_aisles.dart';

/// Shopping's own settings: the aisles in walking order, and how the list
/// behaves while you shop.
class ShoppingSettingsPage extends StatefulWidget {
  const ShoppingSettingsPage({super.key, required this.database});

  final ShoppingDatabase database;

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
    } catch (_) {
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

  bool _taken(String name, {String? except}) => _aisles.any(
    (aisle) =>
        aisle.name.toLowerCase() == name.trim().toLowerCase() &&
        aisle.name.toLowerCase() != except?.toLowerCase(),
  );

  Future<String?> _askName({String? current}) => showDialog<String>(
    context: context,
    builder: (context) => _AisleNameDialog(
      current: current,
      taken: (name) => _taken(name, except: current),
    ),
  );

  Future<void> _addAisle() async {
    final name = await _askName();
    if (name == null || !mounted) return;
    await _saveAisles([..._aisles, (name: name, hidden: false)]);
  }

  Future<void> _rename(ShoppingAisle aisle) async {
    final name = await _askName(current: aisle.name);
    if (name == null || name == aisle.name || !mounted) return;
    await _save(() async {
      await widget.database.moveAisle(aisle.name, name);
      await saveShoppingAisles(widget.database, [
        for (final entry in _aisles)
          entry == aisle ? (name: name, hidden: aisle.hidden) : entry,
      ]);
    });
  }

  Future<void> _toggleHidden(ShoppingAisle aisle) => _saveAisles([
    for (final entry in _aisles)
      entry == aisle ? (name: aisle.name, hidden: !aisle.hidden) : entry,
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
    final preset = AislePreset.forName(aisle.name);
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
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.drag_indicator, color: Color(0xff9a9fad)),
                ),
              ),
            ),
            Expanded(
              child: Opacity(
                opacity: aisle.hidden ? .6 : 1,
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: preset?.tint ?? AreaColour.lists.background,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        preset?.icon ?? Icons.local_offer_outlined,
                        size: 18,
                        color: preset?.ink ?? AreaColour.lists.foreground,
                      ),
                    ),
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
            if (aisle.hidden)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: track,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Hidden',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: muted,
                  ),
                ),
              )
            else if (count > 0)
              Text('$count', style: const TextStyle(color: muted)),
            PopupMenuButton<String>(
              tooltip: 'Edit ${aisle.name}',
              enabled: !_saving,
              icon: const Icon(Icons.more_horiz, color: muted),
              onSelected: (action) => switch (action) {
                'rename' => _rename(aisle),
                'hide' => _toggleHidden(aisle),
                _ => _delete(aisle),
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'rename', child: Text('Rename')),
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
              const Padding(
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

class _AisleNameDialog extends StatefulWidget {
  const _AisleNameDialog({required this.taken, this.current});

  final String? current;
  final bool Function(String name) taken;

  @override
  State<_AisleNameDialog> createState() => _AisleNameDialogState();
}

class _AisleNameDialogState extends State<_AisleNameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _name.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.current == null ? 'New aisle' : 'Rename aisle'),
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Aisle name'),
        onFieldSubmitted: (_) => _submit(),
        validator: (value) {
          final name = value?.trim() ?? '';
          if (name.isEmpty) return 'Enter a name';
          if (widget.taken(name)) return 'You already have that aisle';
          return null;
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Save')),
    ],
  );
}

/// Asks for a new aisle name and adds it to the saved aisles.
Future<String?> addShoppingAisle(
  BuildContext context,
  ShoppingDatabase database,
) async {
  final aisles = await loadShoppingAisles(database);
  if (!context.mounted) return null;
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _AisleNameDialog(
      taken: (name) =>
          aisles.any((aisle) => aisle.name.toLowerCase() == name.toLowerCase()),
    ),
  );
  if (name == null) return null;
  await saveShoppingAisles(database, [...aisles, (name: name, hidden: false)]);
  return name;
}
