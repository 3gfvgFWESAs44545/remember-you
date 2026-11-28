import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../data/shopping_database.dart';

typedef _ShoppingDraft = ({
  String name,
  String aisle,
  String quantity,
  String notes,
});
typedef _ShoppingChoice = ({_ShoppingDraft? draft, int? restoreId});

class ShoppingPage extends StatefulWidget {
  const ShoppingPage({
    super.key,
    required this.database,
    this.title = 'Shopping List',
    this.onSync,
    this.addOnOpen = false,
    this.showAddButton = true,
  });

  final ShoppingDatabase database;
  final String title;
  final Future<void> Function()? onSync;
  final bool addOnOpen;
  final bool showAddButton;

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

  Future<void> _save(Future<void> Function() change) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await change();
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
      catalogue = (await _shopping).items
          .where((item) => item.checked)
          .toList();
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
      await _save(() => widget.database.setChecked(id, false));
    } else if (item.draft case final draft?) {
      await _save(
        () => widget.database.addItem(
          draft.name,
          draft.aisle,
          draft.quantity,
          draft.notes,
        ),
      );
    }
  }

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

  Future<void> _collect(ShoppingItem item) async {
    var saved = false;
    await _save(() async {
      await widget.database.setChecked(item.id, true);
      saved = true;
    });
    if (!mounted || !saved) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${item.name} collected'),
          action: SnackBarAction(
            label: 'Undo',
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
                : '${item.quantity} × ${item.name}',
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
        if (aisle != null)
          ColoredBox(
            color: const Color(0xffe4eee5),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              minTileHeight: 45,
              dense: true,
              leading: Icon(_aisleIcon(aisle), color: pine, size: 21),
              title: Text(
                aisle,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: pine,
                ),
              ),
              trailing: Text(
                '${items.length} ${items.length == 1 ? 'item' : 'items'}',
              ),
            ),
          ),
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0) const Divider(height: 1, indent: 18, endIndent: 18),
          _activeItem(items[index]),
        ],
      ],
    ),
  );

  IconData _aisleIcon(String aisle) => switch (aisle.trim().toLowerCase()) {
    'bakery' => Icons.bakery_dining_outlined,
    'fresh' || 'fresh & chilled' || 'produce' => Icons.eco_outlined,
    'frozen' || 'freezer' => Icons.ac_unit_rounded,
    'drinks' || 'beverages' => Icons.local_drink_outlined,
    _ => Icons.local_offer_outlined,
  };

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
                        IconButton.filledTonal(
                          icon: const Icon(
                            Icons.add_shopping_cart_outlined,
                            size: 20,
                          ),
                          tooltip: 'Re-add ${item.name}',
                          onPressed: _saving
                              ? null
                              : () => _save(
                                  () => widget.database.setChecked(
                                    item.id,
                                    false,
                                  ),
                                ),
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
                          }),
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
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (widget.onSync != null)
            IconButton(
              tooltip: 'Sync household shopping',
              onPressed: _saving ? null : () => _save(widget.onSync!),
              icon: const Icon(Icons.sync),
            ),
        ],
      ),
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
          return DecoratedBox(
            decoration: const BoxDecoration(gradient: blushWash),
            child: SizedBox.expand(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 116),
                    children: [
                      _ShoppingSummary(
                        count: active.length,
                        aisles: aisles.length,
                        hasCollected: catalogue.isNotEmpty,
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

class _ShoppingSummary extends StatelessWidget {
  const _ShoppingSummary({
    required this.count,
    required this.aisles,
    required this.hasCollected,
  });

  final int count;
  final int aisles;
  final bool hasCollected;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0xffd2e2d6)),
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        colors: [Color(0xfff2f5e9), Color(0xffdcece1)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                count == 0 && hasCollected
                    ? 'All checked off'
                    : '$count ${count == 1 ? 'item' : 'items'} to get',
                style: editorial.copyWith(color: pine, fontSize: 36),
              ),
              if (aisles > 0) ...[
                const SizedBox(height: 4),
                Text(
                  'Across $aisles ${aisles == 1 ? 'aisle' : 'aisles'}',
                  style: const TextStyle(color: pine),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        ExcludeSemantics(
          child: CircleAvatar(
            radius: 25,
            backgroundColor: const Color(0xbbffffff),
            foregroundColor: pine,
            child: Icon(
              count == 0 && hasCollected
                  ? Icons.check_rounded
                  : Icons.shopping_basket_outlined,
            ),
          ),
        ),
      ],
    ),
  );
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
                  autofocus: widget.item == null,
                  enabled: !_saving,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Item'),
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter an item'
                      : null,
                ),
              ),
              if (widget.item == null && _query.isNotEmpty)
                for (final match
                    in widget.catalogue
                        .where(
                          (item) => item.name.toLowerCase().contains(_query),
                        )
                        .take(4))
                  ListTile(
                    title: Text(match.name),
                    subtitle: Text(match.aisle),
                    trailing: const Icon(Icons.add_shopping_cart),
                    onTap: () => Navigator.pop<_ShoppingChoice>(context, (
                      draft: null,
                      restoreId: match.id,
                    )),
                  ),
              const SizedBox(height: 10),
              MergeSemantics(
                child: TextFormField(
                  controller: _aisle,
                  enabled: !_saving,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Aisle'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter an aisle'
                      : null,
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
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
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
          onPressed: _saving ? null : _submit,
          child: Text(widget.item == null ? 'Add' : 'Save'),
        ),
      ],
    ),
  );
}
