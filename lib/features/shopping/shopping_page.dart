import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../data/shopping_database.dart';
import 'shopping_sound_platform.dart'
    if (dart.library.js_interop) 'shopping_sound_web.dart';

typedef _ShoppingDraft = ({
  String name,
  String aisle,
  String quantity,
  String notes,
});
typedef _ShoppingChoice = ({_ShoppingDraft? draft, int? restoreId});

enum _AislePreset {
  fresh(
    'Fruit & Veg',
    Icons.eco_outlined,
    Color(0xffdef0e1),
    Color(0xff235440),
    'fresh',
  ),
  meat(
    'Meat & Fish',
    Icons.set_meal_outlined,
    Color(0xfff9e0e2),
    Color(0xff803941),
    'meat',
  ),
  dairy(
    'Dairy',
    Icons.egg_alt_outlined,
    Color(0xffffefcf),
    Color(0xff6e5224),
    'dairy',
  ),
  worldFood(
    'World Food',
    Icons.public_rounded,
    Color(0xffe4e8fa),
    Color(0xff454c83),
    'world-food',
  ),
  cupboard(
    'Food Cupboard',
    Icons.inventory_2_outlined,
    Color(0xfff6e6d6),
    Color(0xff70462b),
    'cupboard',
  ),
  bakery(
    'Bakery',
    Icons.bakery_dining_outlined,
    Color(0xffffead7),
    Color(0xff76482c),
    'bakery',
  ),
  snacks(
    'Treats & Snacks',
    Icons.cookie_outlined,
    Color(0xfff9e4d7),
    Color(0xff85492f),
    'snacks',
  ),
  drinks(
    'Drinks',
    Icons.local_drink_outlined,
    Color(0xffeee3f8),
    Color(0xff674582),
    'drinks',
  ),
  alcohol(
    'Beer, Wine & Spirits',
    Icons.wine_bar_outlined,
    Color(0xfff3e2eb),
    Color(0xff723c5a),
    'alcohol',
  ),
  household(
    'Household',
    Icons.cleaning_services_outlined,
    Color(0xffdbf0ec),
    Color(0xff2f5d55),
    'household',
  ),
  beauty(
    'Health & Beauty',
    Icons.spa_outlined,
    Color(0xfff8e2ec),
    Color(0xff794766),
    'beauty',
  ),
  baby(
    'Baby & Toddler',
    Icons.child_care_rounded,
    Color(0xffffefda),
    Color(0xff82562d),
    'baby',
  ),
  pets(
    'Pets',
    Icons.pets_outlined,
    Color(0xffe6edda),
    Color(0xff4f6337),
    'pets',
  ),
  frozen(
    'Frozen',
    Icons.ac_unit_rounded,
    Color(0xffdceefa),
    Color(0xff244f72),
    'frozen',
  );

  const _AislePreset(this.label, this.icon, this.tint, this.ink, this.art);

  final String label;
  final IconData icon;
  final Color tint;
  final Color ink;
  final String art;

  static _AislePreset? forName(String name) =>
      switch (name.trim().toLowerCase()) {
        'fresh' || 'fresh & chilled' || 'produce' => fresh,
        'pantry' => cupboard,
        'toiletries' => beauty,
        'freezer' => frozen,
        'beverages' => drinks,
        final normalized =>
          values
              .where((aisle) => aisle.label.toLowerCase() == normalized)
              .firstOrNull,
      };
}

class ShoppingPage extends StatefulWidget {
  const ShoppingPage({
    super.key,
    required this.database,
    this.title = 'Shopping List',
    this.onSync,
    this.addOnOpen = false,
    this.showAddButton = true,
    this.showAppBar = true,
  });

  final ShoppingDatabase database;
  final String title;
  final Future<void> Function()? onSync;
  final bool addOnOpen;
  final bool showAddButton;
  final bool showAppBar;

  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  late var _shopping = _loadShopping();
  bool _saving = false;
  bool _byAisle = true;
  bool _catalogueExpanded = false;
  final _catalogueSearch = TextEditingController();
  StreamSubscription<void>? _sharedChanges;

  @override
  void initState() {
    super.initState();
    if (widget.addOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _addItem();
      });
    }
    _sharedChanges = widget.database.sharedUpdates.listen((_) {
      if (mounted) _reload();
    });
  }

  @override
  void dispose() {
    _sharedChanges?.cancel();
    _catalogueSearch.dispose();
    super.dispose();
  }

  Future<({List<ShoppingItem> items, List<String> order})>
  _loadShopping() async {
    final items = await widget.database.loadItems();
    final stored = await widget.database.readSetting('aisleOrder');
    final order = stored == null
        ? <String>[]
        : List<String>.from(jsonDecode(stored) as List);
    return (items: items, order: order);
  }

  void _reload() {
    setState(() {
      _shopping = _loadShopping();
    });
  }

  Future<void> _reorder(Map<String, String> names) async {
    final list = names.keys.toList();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Aisle order'),
          content: SizedBox(
            width: 420,
            height: 260,
            child: ReorderableListView.builder(
              itemCount: list.length,
              buildDefaultDragHandles: false,
              onReorderItem: (oldIndex, newIndex) => refresh(() {
                list.insert(newIndex, list.removeAt(oldIndex));
              }),
              itemBuilder: (context, index) => ListTile(
                key: ValueKey(list[index]),
                title: Text(names[list[index]]!),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Move ${names[list[index]]!} up',
                      onPressed: index == 0
                          ? null
                          : () => refresh(() {
                              list.insert(index - 1, list.removeAt(index));
                            }),
                      icon: const Icon(Icons.keyboard_arrow_up),
                    ),
                    ReorderableDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.drag_handle),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, list),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    await _save(
      () => widget.database.writeSetting('aisleOrder', jsonEncode(result)),
    );
  }

  Future<void> _save(Future<void> Function() change, {String? sound}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await change();
      if (sound != null) unawaited(playShoppingSound(sound));
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the shopping list.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addItem() async {
    List<ShoppingItem> catalogue;
    try {
      catalogue = (await _shopping).items;
    } catch (_) {
      catalogue = [];
    }
    if (!mounted) return;
    final item = await showDialog<_ShoppingChoice>(
      context: context,
      builder: (_) => _ShoppingItemDialog(catalogue: catalogue),
    );
    if (item == null || !mounted) return;
    if (item.restoreId case final int id) {
      await _restoreItem(id);
    } else if (item.draft case final draft?) {
      await _save(
        () => widget.database.addItem(
          draft.name,
          draft.aisle,
          draft.quantity,
          draft.notes,
        ),
        sound: 'add',
      );
    }
  }

  Future<void> _restoreItem(int id) =>
      _save(() => widget.database.setChecked(id, false), sound: 'add');

  Future<void> _editItem(ShoppingItem item) async {
    final result = await showDialog<_ShoppingChoice>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ShoppingItemDialog(
        item: item,
        onSave: (draft) => widget.database.editItem(
          item,
          name: draft.name,
          aisle: draft.aisle,
          quantity: draft.quantity,
          notes: draft.notes,
        ),
      ),
    );
    if (result != null && mounted) _reload();
  }

  Widget _editItemButton(ShoppingItem item) => IconButton(
    tooltip: 'Edit ${item.name}',
    onPressed: _saving ? null : () => _editItem(item),
    icon: const Icon(Icons.edit_outlined, size: 20),
  );

  Future<void> _deleteCollected(ShoppingItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${item.name}?'),
        content: Text(
          widget.database.sharedShopping
              ? 'This removes the item from your household catalogue when you sync.'
              : 'This removes the item from Collected and from shopping suggestions.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete item'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _save(() async {
      await widget.database.deleteCollectedItem(item);
      if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    });
  }

  Future<void> _collect(ShoppingItem item) async {
    var saved = false;
    await _save(() async {
      await widget.database.setChecked(item.id, true);
      saved = true;
    }, sound: 'collect');
    if (!mounted || !saved) return;
    const undoDuration = Duration(seconds: 10);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          duration: undoDuration,
          persist: false,
          backgroundColor: pine,
          content: TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: 0),
            duration: undoDuration,
            child: Text(
              '${item.name} collected',
              style: const TextStyle(color: warmWhite),
            ),
            builder: (context, remaining, label) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                label!,
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 3,
                    width: double.infinity,
                    child: ColoredBox(
                      color: const Color(0x33ffffff),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: remaining,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xffb7dbc8), Color(0xffefd6a4)],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          action: SnackBarAction(
            label: 'Undo',
            textColor: warmWhite,
            onPressed: () =>
                _save(() => widget.database.setChecked(item.id, false)),
          ),
        ),
      );
  }

  Widget _activeItem(ShoppingItem item) => Row(
    key: ValueKey(item.id),
    children: [
      Expanded(
        child: CheckboxListTile(
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(
            item.quantity.isEmpty
                ? item.name
                : '${item.name} × ${item.quantity}',
          ),
          subtitle: !_byAisle
              ? Text(
                  [
                    item.aisle,
                    if (item.notes.isNotEmpty) item.notes,
                  ].join(' · '),
                )
              : item.notes.isEmpty
              ? null
              : Text(item.notes),
          value: false,
          onChanged: _saving ? null : (_) => _collect(item),
        ),
      ),
      _editItemButton(item),
      const SizedBox(width: 4),
    ],
  );

  Widget _itemsCard(List<ShoppingItem> items, {String? aisle}) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        if (aisle != null) _AisleHeader(name: aisle, count: items.length),
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0) const Divider(height: 1, indent: 18, endIndent: 18),
          _activeItem(items[index]),
        ],
      ],
    ),
  );

  Widget _catalogueCard(List<ShoppingItem> catalogue) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      initiallyExpanded: _catalogueExpanded,
      onExpansionChanged: (expanded) => _catalogueExpanded = expanded,
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      leading: const CircleAvatar(
        backgroundColor: Color(0xffe9e1f3),
        foregroundColor: plum,
        child: Icon(Icons.inventory_2_outlined, size: 20),
      ),
      title: Text(
        'Collected (${catalogue.length})',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: const Text('Re-add items from your catalogue'),
      children: [
        ValueListenableBuilder(
          valueListenable: _catalogueSearch,
          builder: (context, value, _) {
            final query = value.text.trim().toLowerCase();
            final matches = catalogue.where(
              (item) =>
                  '${item.name} ${item.aisle}'.toLowerCase().contains(query),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _catalogueSearch,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    labelText: 'Find a past item',
                    suffixIcon: value.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear catalogue search',
                            onPressed: _catalogueSearch.clear,
                            icon: const Icon(Icons.close_rounded),
                          ),
                  ),
                ),
                if (matches.isEmpty)
                  const ListTile(title: Text('No matching items')),
                for (final item in matches)
                  ListTile(
                    contentPadding: const EdgeInsets.only(left: 4),
                    title: Text(item.name),
                    subtitle: Text(
                      [
                        item.aisle,
                        if (item.quantity.isNotEmpty) 'Qty ${item.quantity}',
                        if (item.notes.isNotEmpty) item.notes,
                      ].join(' · '),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _editItemButton(item),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 20),
                          tooltip: 'Delete ${item.name}',
                          onPressed: _saving
                              ? null
                              : () => _deleteCollected(item),
                        ),
                        IconButton.filledTonal(
                          icon: const Icon(
                            Icons.add_shopping_cart_outlined,
                            size: 20,
                          ),
                          tooltip: 'Re-add ${item.name}',
                          onPressed: _saving
                              ? null
                              : () => _restoreItem(item.id),
                        ),
                      ],
                    ),
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _saving
                        ? null
                        : () => _save(() async {
                            await widget.database.restoreShoppingItems();
                            if (mounted) _catalogueSearch.clear();
                          }, sound: 'add'),
                    icon: const Icon(Icons.restore_rounded, size: 18),
                    label: const Text('Restore all'),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              actions: [
                if (widget.onSync != null)
                  IconButton(
                    tooltip: 'Sync household shopping',
                    onPressed: _saving ? null : () => _save(widget.onSync!),
                    icon: const Icon(Icons.sync),
                  ),
              ],
            )
          : null,
      floatingActionButton: !widget.showAddButton
          ? null
          : FloatingActionButton(
              onPressed: _saving ? null : _addItem,
              tooltip: 'Add item',
              shape: const CircleBorder(),
              child: const Icon(Icons.add),
            ),
      body: FutureBuilder(
        future: _shopping,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: OutlinedButton(
                onPressed: _reload,
                child: const Text('Could not load shopping list. Retry'),
              ),
            );
          }
          final shopping = snapshot.data;
          if (shopping == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = shopping.items;
          final known = {
            for (final item in items) item.aisle.toLowerCase(): item.aisle,
          };
          final ordered = {
            for (final aisle in shopping.order)
              if (known.containsKey(aisle)) aisle: known[aisle]!,
            ...known,
          };
          final aisles = <String, List<ShoppingItem>>{};
          final catalogue = <ShoppingItem>[];
          for (final item in items) {
            if (item.checked) {
              catalogue.add(item);
            } else {
              aisles.putIfAbsent(item.aisle.toLowerCase(), () => []).add(item);
            }
          }

          final active = items.where((item) => !item.checked).toList();
          final count = active.length;
          final aisleCount = aisles.length;
          final summary = switch (count) {
            0 when catalogue.isNotEmpty => 'All checked off',
            0 => 'No items to get yet',
            _ =>
              '$count ${count == 1 ? 'item' : 'items'} to get · '
                  '$aisleCount ${aisleCount == 1 ? 'aisle' : 'aisles'}',
          };
          return DecoratedBox(
            decoration: const BoxDecoration(gradient: blushWash),
            child: SizedBox.expand(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      18,
                      14 +
                          (widget.showAppBar
                              ? 0
                              : MediaQuery.paddingOf(context).top),
                      18,
                      116,
                    ),
                    children: [
                      SectionBanner(
                        title: widget.title,
                        subtitle: summary,
                        art: SectionArtwork.shopping,
                      ),
                      if (!widget.showAppBar && widget.onSync != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _save(widget.onSync!),
                            icon: const Icon(Icons.sync),
                            label: const Text('Sync household shopping'),
                          ),
                        ),
                      if (active.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(
                                  value: true,
                                  label: Text('By aisle'),
                                ),
                                ButtonSegment(
                                  value: false,
                                  label: Text('All items'),
                                ),
                              ],
                              selected: {_byAisle},
                              onSelectionChanged: (selection) =>
                                  setState(() => _byAisle = selection.single),
                            ),
                            if (_byAisle && ordered.length > 1)
                              TextButton.icon(
                                onPressed: _saving
                                    ? null
                                    : () => _reorder(ordered),
                                icon: const Icon(Icons.sort),
                                label: const Text('Aisle order'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_byAisle) ...[
                          for (final entry in ordered.entries)
                            if (aisles[entry.key] case final items?)
                              _itemsCard(items, aisle: entry.value),
                        ] else
                          _itemsCard(active),
                      ],
                      if (catalogue.isNotEmpty) ...[
                        SizedBox(height: active.isEmpty ? 12 : 4),
                        _catalogueCard(catalogue),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _AisleHeader extends StatelessWidget {
  const _AisleHeader({required this.name, required this.count});

  final String name;
  final int count;

  @override
  Widget build(BuildContext context) {
    final preset = _AislePreset.forName(name);
    final tint = preset?.tint ?? const Color(0xffe4eee5);
    final foreground = preset?.ink ?? pine;
    return ColoredBox(
      color: tint,
      child: Stack(
        children: [
          if (preset?.art case final art?) ...[
            Positioned.fill(
              child: Image.asset(
                'assets/art/aisle-$art.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(1, 0),
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      tint,
                      tint.withValues(alpha: .93),
                      tint.withValues(alpha: 0),
                    ],
                    stops: const [0, .46, .93],
                  ),
                ),
              ),
            ),
          ],
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 4,
            ),
            minTileHeight: 57,
            dense: true,
            leading: CircleAvatar(
              radius: 17,
              backgroundColor: Colors.white.withValues(alpha: .66),
              foregroundColor: foreground,
              child: Icon(preset?.icon ?? Icons.local_offer_outlined, size: 19),
            ),
            title: Text(
              name,
              style: TextStyle(fontWeight: FontWeight.w800, color: foreground),
            ),
            subtitle: Text(
              '$count ${count == 1 ? 'item' : 'items'}',
              style: TextStyle(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShoppingItemDialog extends StatefulWidget {
  const _ShoppingItemDialog({
    this.catalogue = const [],
    this.item,
    this.onSave,
  });

  final List<ShoppingItem> catalogue;
  final ShoppingItem? item;
  final Future<void> Function(_ShoppingDraft)? onSave;

  @override
  State<_ShoppingItemDialog> createState() => _ShoppingItemDialogState();
}

class _ShoppingItemDialogState extends State<_ShoppingItemDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name);
  late final _aisle = TextEditingController(text: widget.item?.aisle);
  late final _quantity = TextEditingController(text: widget.item?.quantity);
  late final _notes = TextEditingController(text: widget.item?.notes);
  String _query = '';
  String? _error;
  bool _saving = false;
  late bool _showDetails = widget.item != null;

  List<ShoppingItem> get _matches {
    if (_query.isEmpty) return const [];
    final matches = widget.catalogue
        .where((item) => item.name.toLowerCase().contains(_query))
        .toList();
    matches.sort((a, b) {
      final exactA = a.name.toLowerCase() == _query;
      final exactB = b.name.toLowerCase() == _query;
      if (exactA != exactB) return exactA ? -1 : 1;
      if (a.checked != b.checked) return a.checked ? -1 : 1;
      return a.name.compareTo(b.name);
    });
    return matches.take(6).toList();
  }

  void _continue() {
    if (_query.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _showDetails = true);
  }

  @override
  void dispose() {
    _name.dispose();
    _aisle.dispose();
    _quantity.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    final draft = (
      name: _name.text.trim(),
      aisle: _aisle.text.trim(),
      quantity: _quantity.text.trim(),
      notes: _notes.text.trim(),
    );
    if (widget.onSave case final save?) {
      setState(() {
        _saving = true;
        _error = null;
      });
      try {
        await save(draft);
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          _error = switch (error) {
            DuplicateShoppingItemException() =>
              'That item is already saved in this aisle.',
            StaleRecordException() =>
              'This item changed. Reopen it to edit the latest version.',
            _ => 'Could not save changes. Try again.',
          };
        });
        return;
      }
    }
    if (mounted) {
      Navigator.pop<_ShoppingChoice>(context, (draft: draft, restoreId: null));
    }
  }

  Future<void> _pickAisle() async {
    FocusScope.of(context).unfocus();
    final selected = _AislePreset.forName(_aisle.text);
    final aisle = await showModalBottomSheet<_AislePreset>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  'Choose an aisle',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    for (final preset in _AislePreset.values)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: preset.tint,
                          foregroundColor: preset.ink,
                          child: Icon(preset.icon, size: 20),
                        ),
                        title: Text(preset.label),
                        selected: selected == preset,
                        trailing: selected == preset
                            ? const Icon(Icons.check_rounded)
                            : null,
                        onTap: () => Navigator.pop(context, preset),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && aisle != null) _aisle.text = aisle.label;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(
        widget.item == null ? 'Add shopping item' : 'Edit shopping item',
      ),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MergeSemantics(
                child: TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  autofocus: widget.item == null && !_showDetails,
                  enabled: !_saving,
                  textInputAction: _showDetails
                      ? TextInputAction.next
                      : TextInputAction.search,
                  onFieldSubmitted: _showDetails
                      ? null
                      : (_) {
                          if (_matches.isEmpty)
                            _continue();
                          else
                            FocusScope.of(context).unfocus();
                        },
                  decoration: InputDecoration(
                    labelText: 'Item',
                    hintText: _showDetails
                        ? null
                        : 'Search previous items or enter a new one',
                    prefixIcon: _showDetails
                        ? null
                        : const Icon(Icons.search_rounded),
                  ),
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter an item'
                      : null,
                ),
              ),
              if (!_showDetails)
                for (final match in _matches)
                  ListTile(
                    title: Text(match.name),
                    subtitle: Text(
                      match.checked
                          ? match.aisle
                          : '${match.aisle} · Already on list',
                    ),
                    trailing: Icon(
                      match.checked
                          ? Icons.add_shopping_cart
                          : Icons.check_rounded,
                    ),
                    enabled: match.checked,
                    onTap: !match.checked
                        ? null
                        : () => Navigator.pop<_ShoppingChoice>(context, (
                            draft: null,
                            restoreId: match.id,
                          )),
                  ),
              if (_showDetails) ...[
                const SizedBox(height: 10),
                MergeSemantics(
                  child: TextFormField(
                    controller: _aisle,
                    textCapitalization: TextCapitalization.sentences,
                    enabled: !_saving,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Aisle'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter an aisle'
                        : null,
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _saving ? null : _pickAisle,
                    icon: const Icon(Icons.grid_view_rounded),
                    label: const Text('Choose an aisle'),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _quantity,
                  enabled: !_saving,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Quantity'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _notes,
                  textCapitalization: TextCapitalization.sentences,
                  enabled: !_saving,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
              ],
              if (_error case final message?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : _showDetails
              ? _submit
              : _query.isEmpty
              ? null
              : _continue,
          child: Text(
            !_showDetails
                ? 'Add new item'
                : widget.item == null
                ? 'Add'
                : 'Save',
          ),
        ),
      ],
    ),
  );
}
