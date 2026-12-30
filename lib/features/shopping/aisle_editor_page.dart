import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/painted_tile.dart';
import '../../app/palette.dart';
import 'aisle_icons.dart';
import 'shopping_aisles.dart';

/// Name an aisle and choose its icon and colour. Until someone picks their own,
/// the icon follows the name as they type. Closes with the aisle to save.
class AisleEditorPage extends StatefulWidget {
  const AisleEditorPage({super.key, required this.aisles, this.aisle});

  /// The aisles already saved, so a name isn't used twice.
  final List<ShoppingAisle> aisles;

  /// The one to change, or null for a new one.
  final ShoppingAisle? aisle;

  @override
  State<AisleEditorPage> createState() => _AisleEditorPageState();
}

class _AisleEditorPageState extends State<AisleEditorPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.aisle?.name)
    ..addListener(() => setState(() {}));
  final _search = TextEditingController();
  late var _icon = widget.aisle?.icon;
  late var _colour = widget.aisle?.colour;

  @override
  void dispose() {
    _name.dispose();
    _search.dispose();
    super.dispose();
  }

  /// The name the look comes from. Renaming an aisle keeps how it looks, unless
  /// it was only the plain basket tag and the new name suits something better.
  String get _lookName {
    final typed = _name.text.trim();
    final before = widget.aisle?.name;
    if (before == null) return typed;
    return aisleLook(before).icon == 'aisle-other' ? typed : before;
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final name = _name.text.trim();
    final before = widget.aisle;
    var icon = _icon;
    var colour = _colour;
    if (before != null && name != before.name && _lookName == before.name) {
      final look = aisleLook(before.name, icon: icon, colour: colour);
      icon = look.icon;
      colour = look.colour;
    }
    Navigator.pop<ShoppingAisle>(context, (
      name: name,
      hidden: before?.hidden ?? false,
      icon: icon,
      colour: colour,
    ));
  }

  String? _checkName(String? value) {
    final name = value?.trim().toLowerCase() ?? '';
    if (name.isEmpty) return 'Enter a name';
    final taken = widget.aisles.any(
      (aisle) => aisle != widget.aisle && aisle.name.toLowerCase() == name,
    );
    return taken ? 'You already have that aisle' : null;
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    ),
  );

  Widget _colourCircle(AisleColour option, {required bool selected}) =>
      Semantics(
        button: true,
        selected: selected,
        label: option.label,
        excludeSemantics: true,
        onTap: () => setState(() => _colour = option),
        child: InkResponse(
          key: ValueKey('aisle-colour-${option.name}'),
          radius: 26,
          onTap: () => setState(() => _colour = option),
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Container(
                width: 38,
                height: 38,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? option.colour : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: option.colour,
                  ),
                  child: selected
                      ? const Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: Color(0xffffffff),
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      );

  Widget _iconGrid(List<AisleIcon> icons, String selected, Color colour) =>
      SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 72,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
        ),
        itemCount: icons.length,
        itemBuilder: (context, index) {
          final icon = icons[index];
          final chosen = icon.key == selected;
          void pick() => setState(() => _icon = icon.key);
          return Semantics(
            button: true,
            selected: chosen,
            label: icon.label,
            excludeSemantics: true,
            onTap: pick,
            child: Tooltip(
              message: icon.label,
              excludeFromSemantics: true,
              child: InkWell(
                key: ValueKey('aisle-icon-${icon.key}'),
                borderRadius: BorderRadius.circular(18),
                onTap: pick,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: chosen ? accent : Colors.transparent,
                      width: 2.5,
                    ),
                  ),
                  child: PaintedTile(
                    icon.key,
                    size: 50,
                    colour: chosen ? colour : null,
                  ),
                ),
              ),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final look = aisleLook(_lookName, icon: _icon, colour: _colour);
    final colour = look.colour.colour;
    final query = _search.text.trim();
    final found = searchAisleIcons(query);
    const sides = EdgeInsets.symmetric(horizontal: 18);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.aisle == null ? 'New aisle' : 'Edit aisle'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: sides,
                sliver: SliverList.list(
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                      decoration: BoxDecoration(
                        color: porcelain,
                        borderRadius: BorderRadius.circular(22),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color.lerp(
                              porcelain,
                              colour,
                              palette.dark ? .2 : .17,
                            )!,
                            porcelain,
                          ],
                        ),
                      ),
                      child: Row(
                        children: [
                          PaintedTile(look.icon, size: 60, colour: colour),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Form(
                              key: _form,
                              child: TextFormField(
                                controller: _name,
                                autofocus: widget.aisle == null,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                textInputAction: TextInputAction.done,
                                decoration: const InputDecoration(
                                  labelText: 'Aisle name',
                                ),
                                validator: _checkName,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _heading('Colour'),
                    Wrap(
                      children: [
                        for (final option in AisleColour.values)
                          _colourCircle(
                            option,
                            selected: option == look.colour,
                          ),
                      ],
                    ),
                    _heading('Icon'),
                    TextField(
                      key: const ValueKey('aisle-icon-search'),
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search icons, such as dog or paint',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => setState(_search.clear),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (found.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                        child: Text(
                          'No icons match “$query”. Try another word.',
                          style: TextStyle(color: muted),
                        ),
                      ),
                  ],
                ),
              ),
              if (query.isNotEmpty)
                SliverPadding(
                  padding: sides,
                  sliver: _iconGrid(found, look.icon, colour),
                )
              else
                for (final group in aisleIconGroups) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        group.title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: muted,
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: sides,
                    sliver: _iconGrid(group.icons, look.icon, colour),
                  ),
                ],
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      ),
    );
  }
}
