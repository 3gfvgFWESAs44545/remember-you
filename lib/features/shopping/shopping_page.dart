import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/festive_cards.dart';
import '../../app/list_menu.dart';
import '../../app/palette.dart';
import '../../data/app_database.dart';
import '../../data/extra_tools.dart';
import '../../data/list_sort.dart';
import '../lists/list_copy.dart';
import '../lists/list_options.dart';
import 'shopping_aisles.dart';
import 'shopping_settings_page.dart';
import 'usuals.dart';
import '../../log_error.dart';
import 'shopping_sound_platform.dart'
    if (dart.library.js_interop) 'shopping_sound_web.dart';

typedef _ShoppingDraft = ({
  String name,
  String aisle,
  String quantity,
  String notes,
});
typedef _Shopping = ({
  List<ShoppingItem> items,
  ShoppingPreferences preferences,

  /// The order things were dragged into, for My own order.
  List<String> order,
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
    this.showAppBar = true,
  });

  final AppDatabase database;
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
  bool _catalogueExpanded = false;
  bool _sounds = true;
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

  Future<_Shopping> _loadShopping() async {
    final items = await widget.database.loadItems();
    final preferences = await loadShoppingPreferences(
      widget.database,
      items: items,
    );
    _sounds = preferences.sounds;
    return (
      items: items,
      preferences: preferences,
      order: await widget.database.readListOrder(AppList.shopping),
    );
  }

  void _reload() {
    setState(() {
      _shopping = _loadShopping();
    });
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ShoppingSettingsPage(database: widget.database),
      ),
    );
    if (mounted) _reload();
  }

  /// Everything to do with the whole list, from its ⋯ button. [aisles] is
  /// what's on the list as it's shown, under its aisle names when it has them.
  Future<void> _openOptions(
    _Shopping shopping,
    Map<String, List<ShoppingItem>> aisles,
  ) async {
    final shown = aisles.values.expand((items) => items);
    final byName = {
      for (final item in shown) shoppingOrderKey(item.name): item,
    };
    await showListOptions(
      context,
      database: widget.database,
      list: AppList.shopping,
      sort: shopping.preferences.sort,
      copy: ListCopy(
        title: 'Shopping List',
        detailsLabel: 'Amounts and notes',
        left: 'to get',
        roomToAdd: true,
        sections: [
          for (final MapEntry(key: aisle, value: items) in aisles.entries)
            (
              heading: aisle,
              items: [
                for (final item in items)
                  CopyItem(
                    item.name,
                    amount: item.quantity,
                    notes: item.notes,
                    done: item.checked,
                  ),
              ],
            ),
        ],
      ),
      order: [
        for (final MapEntry(:key, value: item) in byName.entries)
          (keys: [key], title: item.name, detail: item.aisle),
      ],
      known: {for (final item in shopping.items) shoppingOrderKey(item.name)},
      extra: [
        (
          art: 'menu-usuals',
          label: 'Add my usuals',
          detail: 'What you buy most weeks',
          run: () => _addUsuals(shopping.items),
        ),
      ],
      settings: (
        detail: 'Aisles, ticked-off items, sounds',
        open: _openSettings,
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _addUsuals(List<ShoppingItem> items) async {
    final ids = await pickUsuals(context, widget.database, items);
    if (ids == null || ids.isEmpty || !mounted) return;
    await _save(() async {
      await widget.database.addBackItems(ids);
      final trip = await _trip();
      if (trip.any(ids.contains)) {
        await saveTickedThisTrip(widget.database, trip.difference(ids));
      }
    }, sound: 'add');
  }

  Future<Set<int>> _trip() async {
    try {
      return (await _shopping).preferences.tickedThisTrip;
    } catch (error, stack) {
      logError(error, stack);
      return {};
    }
  }

  Future<void> _finishTrip() =>
      _save(() => saveTickedThisTrip(widget.database, {}));

  Future<void> _save(Future<void> Function() change, {String? sound}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await change();
      if (sound != null && _sounds) unawaited(playShoppingSound(sound));
      if (mounted) _reload();
    } catch (error, stack) {
      logError(error, stack);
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
    } catch (error, stack) {
      logError(error, stack);
      catalogue = [];
    }
    if (!mounted) return;
    final item = await showDialog<_ShoppingChoice>(
      context: context,
      builder: (_) =>
          _ShoppingItemDialog(catalogue: catalogue, database: widget.database),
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

  Future<void> _restoreItem(int id) => _save(() async {
    await widget.database.setChecked(id, false);
    final trip = await _trip();
    if (trip.remove(id)) await saveTickedThisTrip(widget.database, trip);
  }, sound: 'add');

  Future<void> _editItem(ShoppingItem item) async {
    final result = await showDialog<_ShoppingChoice>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ShoppingItemDialog(
        item: item,
        database: widget.database,
        onSave: (draft) async {
          await widget.database.editItem(
            item,
            name: draft.name,
            aisle: draft.aisle,
            quantity: draft.quantity,
            notes: draft.notes,
          );
          await renameShoppingItem(widget.database, item.name, draft.name);
        },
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
          widget.database.isHousehold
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
      await forgetUsual(widget.database, item.name);
      if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    });
  }

  Future<void> _collect(ShoppingItem item) async {
    var saved = false;
    await _save(() async {
      await widget.database.setChecked(item.id, true);
      final trip = await _trip();
      if (trip.add(item.id)) await saveTickedThisTrip(widget.database, trip);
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
              style: TextStyle(color: warmWhite),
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
            onPressed: () => _restoreItem(item.id),
          ),
        ),
      );
  }

  Widget _activeItem(ShoppingItem item, {required bool byAisle}) => Row(
    key: ValueKey(item.id),
    children: [
      Expanded(
        child: CheckboxListTile(
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(
            item.quantity.isEmpty
                ? item.name
                : '${item.name} × ${item.quantity}',
            style: item.checked
                ? TextStyle(
                    color: muted,
                    decoration: TextDecoration.lineThrough,
                  )
                : null,
          ),
          subtitle: !byAisle
              ? Text(
                  [
                    item.aisle,
                    if (item.notes.isNotEmpty) item.notes,
                  ].join(' · '),
                )
              : item.notes.isEmpty
              ? null
              : Text(item.notes),
          value: item.checked,
          onChanged: _saving
              ? null
              : (_) => item.checked ? _restoreItem(item.id) : _collect(item),
        ),
      ),
      _editItemButton(item),
      const SizedBox(width: 4),
    ],
  );

  Widget _itemsCard(List<ShoppingItem> items, {ShoppingAisle? aisle}) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        if (aisle != null)
          _AisleHeader(
            aisle: aisle,
            count: items.where((item) => !item.checked).length,
          ),
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0) const Divider(height: 1, indent: 18, endIndent: 18),
          _activeItem(items[index], byAisle: aisle != null),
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
      leading: CircleAvatar(
        backgroundColor: washFor(const Color(0xffe9e1f3)),
        foregroundColor: accent,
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
          final preferences = shopping.preferences;
          final byAisle = preferences.sort == ListSort.aisle;
          final keep = preferences.ticked == ShoppingTicked.keep;
          final trip = preferences.tickedThisTrip;
          final known = {
            for (final item in items) item.aisle.toLowerCase(): item.aisle,
          };
          // Every aisle an item uses is in the saved ones, in walking order.
          final ordered = {
            for (final aisle in preferences.aisles)
              if (known[aisle.name.toLowerCase()] case final name?)
                aisle.name.toLowerCase(): (
                  name: name,
                  hidden: aisle.hidden,
                  icon: aisle.icon,
                  colour: aisle.colour,
                ),
          };
          final aisles = <String, List<ShoppingItem>>{};
          final catalogue = <ShoppingItem>[];
          final onList = <ShoppingItem>[];
          for (final item in items) {
            final kept = keep && item.checked && trip.contains(item.id);
            if (item.checked && !kept) {
              catalogue.add(item);
            } else {
              onList.add(item);
              aisles.putIfAbsent(item.aisle.toLowerCase(), () => []).add(item);
            }
          }
          final inOrder = switch (preferences.sort) {
            ListSort.own => inOwnOrder(
              // Whatever was added last goes above the rest.
              onList..sort((a, b) => b.id.compareTo(a.id)),
              shopping.order,
              (item) => [shoppingOrderKey(item.name)],
            ),
            _ =>
              onList..sort(
                (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
              ),
          };
          List<ShoppingItem> tickedLast(List<ShoppingItem> items) => [
            ...items.where((item) => !item.checked),
            ...items.where((item) => item.checked),
          ];
          // What's on the list, as it's shown.
          final shown = {
            if (byAisle)
              for (final MapEntry(:key, value: aisle) in ordered.entries)
                if (aisles[key] case final items?) aisle: tickedLast(items),
          };
          final all = byAisle ? const <ShoppingItem>[] : tickedLast(inOrder);

          final active = items.where((item) => !item.checked).toList();
          final ticked = onList.where((item) => item.checked).length;
          final count = active.length;
          final aisleCount = aisles.length;
          final summary = switch (count) {
            0 when ticked > 0 || catalogue.isNotEmpty => 'All ticked off',
            0 => 'No items to get yet',
            _ =>
              '$count to get · '
                  '$aisleCount ${aisleCount == 1 ? 'aisle' : 'aisles'}',
          };
          return ColoredBox(
            color: paper,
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
                        actions: [
                          ListMenuButton(
                            label: listOptionsLabel(AppList.shopping),
                            onPressed: _saving
                                ? null
                                : () => _openOptions(
                                    shopping,
                                    byAisle
                                        ? {
                                            for (final MapEntry(
                                                  key: aisle,
                                                  :value,
                                                )
                                                in shown.entries)
                                              aisle.name: value,
                                          }
                                        : {if (all.isNotEmpty) '': all},
                                  ),
                          ),
                        ],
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
                      if (onList.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 14, bottom: 4),
                          child: catalogue.isNotEmpty
                              ? const FestiveEmptyCard(
                                  picture: 'shopping-done',
                                  title: 'All ticked off',
                                  subtitle: 'Nothing left to get.',
                                  plain: SizedBox.shrink(),
                                )
                              : const FestiveEmptyCard(
                                  picture: 'shopping-empty',
                                  title: 'Nothing on the list',
                                  subtitle: 'Tap + to add something to get.',
                                  plain: SizedBox.shrink(),
                                ),
                        ),
                      if (onList.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        if (byAisle) ...[
                          for (final MapEntry(key: aisle, value: items)
                              in shown.entries)
                            _itemsCard(items, aisle: aisle),
                        ] else
                          _itemsCard(all),
                      ],
                      if (keep && ticked > 0) ...[
                        const SizedBox(height: 4),
                        FilledButton.icon(
                          onPressed: _saving ? null : _finishTrip,
                          icon: const Icon(Icons.done_all_rounded),
                          label: Text(
                            count == 0
                                ? 'Finish the trip'
                                : 'Clear $ticked ticked off',
                          ),
                        ),
                        const SizedBox(height: 10),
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
  const _AisleHeader({required this.aisle, required this.count});

  final ShoppingAisle aisle;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colour = aisleLook(
      aisle.name,
      icon: aisle.icon,
      colour: aisle.colour,
    ).colour.colour;
    return DecoratedBox(
      // The aisle's colour, fading out before the first item.
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colour.withValues(alpha: palette.dark ? .2 : .17),
            colour.withValues(alpha: 0),
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        child: Row(
          children: [
            AisleTile.of(aisle, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                aisle.name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              '$count ${count == 1 ? 'item' : 'items'}',
              style: TextStyle(fontSize: 13, color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShoppingItemDialog extends StatefulWidget {
  const _ShoppingItemDialog({
    required this.database,
    this.catalogue = const [],
    this.item,
    this.onSave,
  });

  final AppDatabase database;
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
    List<ShoppingAisle> aisles;
    try {
      aisles = (await loadShoppingAisles(
        widget.database,
      )).where((aisle) => !aisle.hidden).toList();
    } catch (error, stack) {
      logError(error, stack);
      aisles = [
        for (final preset in AislePreset.values)
          (name: preset.label, hidden: false, icon: null, colour: null),
      ];
    }
    if (!mounted) return;
    final current = _aisle.text.trim().toLowerCase();
    const newAisle = '\u0000new';
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Text(
                  'Choose an aisle',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    for (final aisle in aisles)
                      ListTile(
                        leading: AisleTile.of(aisle),
                        title: Text(aisle.name),
                        selected: aisle.name.toLowerCase() == current,
                        trailing: aisle.name.toLowerCase() == current
                            ? const Icon(Icons.check_rounded)
                            : null,
                        onTap: () => Navigator.pop(context, aisle.name),
                      ),
                    ListTile(
                      leading: const Icon(Icons.add_rounded),
                      title: const Text('New aisle…'),
                      onTap: () => Navigator.pop(context, newAisle),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == newAisle) {
      final name = await addShoppingAisle(context, widget.database);
      if (mounted && name != null) setState(() => _aisle.text = name);
      return;
    }
    setState(() => _aisle.text = choice);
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
                          if (_matches.isEmpty) {
                            _continue();
                          } else {
                            FocusScope.of(context).unfocus();
                          }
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
                // A read-only field isn't announced as a text box, so give it
                // a label and make it a button that opens the aisle picker.
                Semantics(
                  button: true,
                  label: 'Aisle',
                  value: _aisle.text.isEmpty ? 'Choose an aisle' : _aisle.text,
                  excludeSemantics: true,
                  onTap: _saving ? null : _pickAisle,
                  child: TextFormField(
                    controller: _aisle,
                    readOnly: true,
                    enabled: !_saving,
                    onTap: _pickAisle,
                    decoration: const InputDecoration(
                      labelText: 'Aisle',
                      hintText: 'Choose an aisle',
                      suffixIcon: Icon(Icons.expand_more_rounded),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Pick an aisle for this item'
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
