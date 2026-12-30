import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'list_menu.dart';
import 'painted_tile.dart';
import 'sheet.dart';

/// Something to do to one thing.
typedef ItemRun = Future<void> Function();

/// What can be done to one thing, wherever it's opened: the pencil edits it,
/// and ⋯ holds the same edit first, anything extra, then Delete in red.
class ItemMenu {
  const ItemMenu({this.edit, this.more = const [], this.delete});

  final ItemRun? edit;
  final List<ListMenuAction> more;

  /// Asks first, with [confirmDelete].
  final ItemRun? delete;

  /// Whether ⋯ has anything the pencil doesn't.
  bool get hasMore => more.isNotEmpty || delete != null;
}

/// One line about something. With [run], tapping it closes the panel and does
/// that, such as opening a link or choosing who's doing a task.
typedef ItemFact = ({String label, String value, ItemRun? run});

/// The one big button at the bottom of a panel.
typedef ItemMain = ({String label, IconData icon, ItemRun run});

/// Asks what to do with [title] from its ⋯ button.
Future<ItemRun?> _pickFromItemMenu(
  BuildContext context,
  String title,
  ItemMenu menu,
) => showSheet<ItemRun>(
  context,
  builder: (context) {
    Widget row(
      String art,
      String label,
      String detail,
      ItemRun run, {
      bool red = false,
    }) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      leading: PaintedTile(art, size: 42),
      title: Text(label, style: red ? TextStyle(color: coral) : null),
      subtitle: Text(detail),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => Navigator.pop(context, run),
    );
    return ListSheet(
      title: title,
      child: SettingsGroup(
        children: [
          if (menu.edit case final edit?)
            row('stationery', 'Edit', 'The same as the pencil', edit),
          for (final action in menu.more)
            row(action.art, action.label, action.detail, action.run),
          if (menu.delete case final delete?)
            row('bin', 'Delete', 'Asks you first', delete, red: true),
        ],
      ),
    );
  },
);

/// The pencil and ⋯ at the top right of anything that's open, whether it's a
/// panel or a page of its own.
class ItemButtons extends StatelessWidget {
  const ItemButtons({
    super.key,
    required this.title,
    required this.menu,
    this.enabled = true,
    this.onPicked,
  });

  final String title;
  final ItemMenu menu;
  final bool enabled;

  /// Does what was picked. Without it, it's done here.
  final ValueChanged<ItemRun>? onPicked;

  @override
  Widget build(BuildContext context) {
    void pick(ItemRun run) => onPicked == null ? run() : onPicked!(run);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (menu.edit case final edit?)
          CircleIconButton(
            icon: Icons.edit_outlined,
            tooltip: 'Edit $title',
            onPressed: enabled ? () => pick(edit) : null,
          ),
        if (menu.hasMore) ...[
          if (menu.edit != null) const SizedBox(width: 8),
          ListMenuButton(
            label: 'Options for $title',
            onPressed: !enabled
                ? null
                : () async {
                    final run = await _pickFromItemMenu(context, title, menu);
                    if (run != null && context.mounted) pick(run);
                  },
          ),
        ],
      ],
    );
  }
}

/// Opens one thing: what it says, the pencil and ⋯ at the top, and its main
/// button at the bottom. Whatever is picked happens once the panel has closed.
Future<void> showItemSheet(
  BuildContext context, {
  required String title,

  /// Where it belongs, such as "Shopping List".
  String detail = '',
  List<ItemFact> facts = const [],
  ItemMenu menu = const ItemMenu(),
  ItemMain? main,
}) async {
  final shown = [
    for (final fact in facts)
      if (fact.value.trim().isNotEmpty) fact,
  ];
  final run = await showSheet<ItemRun>(
    context,
    builder: (context) => ListSheet(
      title: title,
      detail: detail,
      trailing: menu.edit == null && !menu.hasMore
          ? null
          : ItemButtons(
              title: title,
              menu: menu,
              onPicked: (run) => Navigator.pop(context, run),
            ),
      footer: main == null
          ? null
          : FilledButton.icon(
              onPressed: () => Navigator.pop(context, main.run),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              icon: Icon(main.icon),
              label: Text(main.label),
            ),
      child: shown.isEmpty
          ? const SizedBox(width: double.infinity)
          : SettingsGroup(
              children: [
                for (final fact in shown)
                  _FactRow(
                    fact,
                    onTap: fact.run == null
                        ? null
                        : () => Navigator.pop(context, fact.run),
                  ),
              ],
            ),
    ),
  );
  if (run != null && context.mounted) await run();
}

class _FactRow extends StatelessWidget {
  const _FactRow(this.fact, {required this.onTap});

  final ItemFact fact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      title: Text(
        fact.label,
        style: TextStyle(
          color: muted,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        fact.value,
        style: TextStyle(
          color: ink,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
      ),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    ),
  );
}

/// Asks before anything is deleted. True only when Delete is tapped.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  String detail = '',

  /// Anything to choose first, such as where its items go.
  Widget? child,
}) async =>
    await showSheet<bool>(
      context,
      builder: (context) => ListSheet(
        title: title,
        detail: detail,
        footer: SheetButtons(
          quiet: 'Keep it',
          onQuiet: () => Navigator.pop(context, false),
          main: 'Delete',
          onMain: () => Navigator.pop(context, true),
          red: true,
        ),
        child: child,
      ),
    ) ??
    false;

/// Shows an [EditSheet]. A tap outside it doesn't lose what's been typed.
Future<T?> showEditSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showSheet<T>(
  context,
  isDismissible: false,
  useSafeArea: true,
  builder: builder,
);

/// The layout of a panel for adding or editing something: its fields, with
/// Cancel and Save always in reach above the keyboard.
class EditSheet extends StatelessWidget {
  const EditSheet({
    super.key,
    required this.title,
    required this.child,
    required this.onSave,
    this.save = 'Save',
    this.saving = false,
  });

  final String title;
  final Widget child;
  final String save;

  /// Null while there's nothing to save.
  final VoidCallback? onSave;

  /// While it's being saved, nothing can be tapped.
  final bool saving;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListSheet(
        title: title,
        tall: true,
        footer: SheetButtons(
          quiet: 'Cancel',
          onQuiet: saving ? null : () => Navigator.pop(context),
          main: save,
          onMain: saving ? null : onSave,
        ),
        // Room for a field's label, which sits on its top edge.
        child: Padding(padding: const EdgeInsets.only(top: 6), child: child),
      ),
    ),
  );
}

/// The two buttons at the bottom of a panel, with the main one bigger.
class SheetButtons extends StatelessWidget {
  const SheetButtons({
    super.key,
    required this.quiet,
    required this.onQuiet,
    required this.main,
    required this.onMain,
    this.red = false,
  });

  final String quiet;
  final VoidCallback? onQuiet;
  final String main;
  final VoidCallback? onMain;
  final bool red;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OutlinedButton(
          onPressed: onQuiet,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
          ),
          child: Text(quiet),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        flex: 2,
        child: FilledButton(
          onPressed: onMain,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            backgroundColor: red ? coral : null,
            foregroundColor: red ? paper : null,
          ),
          child: Text(main),
        ),
      ),
    ],
  );
}
