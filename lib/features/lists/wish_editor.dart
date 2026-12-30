import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/painted_tile.dart';
import '../../app/design.dart';
import '../../app/item_sheet.dart';
import '../../app/web_link.dart';
import '../../data/app_database.dart';
import '../../log_error.dart';
import 'wish_settings_page.dart';

/// Copies a wish, ready to paste into a message.
Future<void> copyWish(BuildContext context, HouseholdRecord wish) async {
  final text = [
    for (final key in const ['title', 'link', 'notes'])
      if ((wish.fields[key] ?? '').isNotEmpty) wish.fields[key]!,
  ].join('\n');
  var message = 'Copied. Paste it into a message to share.';
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } catch (error, stack) {
    logError(error, stack);
    message = 'Could not copy the wish.';
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Opens a wish's panel. Its big button adds someone else's wish to your
/// gifts with [onPlan], or opens or copies it when there's nothing to add.
Future<void> openWish(
  BuildContext context,
  HouseholdRecord wish, {

  /// Whose list it's on, such as "My wishes".
  required String list,

  /// Who can see it, for your own.
  String seenBy = '',
  bool planned = false,
  VoidCallback? onPlan,
  bool canCopy = true,
  ItemRun? onEdit,
  ItemRun? onDelete,
}) {
  final fields = wish.fields;
  final link = webLink(fields['link']);
  Future<void> open() => openWebLink(context, link!);
  Future<void> copy() => copyWish(context, wish);
  final add = onPlan != null && !planned;
  return showItemSheet(
    context,
    title: fields['title'] ?? '',
    detail: list,
    facts: [
      (
        label: 'Link',
        value: fields['link'] ?? '',
        run: link == null ? null : open,
      ),
      (label: 'Notes', value: fields['notes'] ?? '', run: null),
      (label: 'Who can see it', value: seenBy, run: null),
      (
        label: 'Your gifts',
        value: planned ? 'It’s in your gifts. Only you can see it.' : '',
        run: null,
      ),
    ],
    menu: ItemMenu(
      edit: onEdit,
      more: [
        if (canCopy && (add || link != null))
          (
            art: 'menu-send',
            label: 'Copy wish',
            detail: 'To paste into a message',
            run: copy,
          ),
      ],
      delete: onDelete,
    ),
    main: add
        ? (
            label: 'Add to your gifts',
            icon: Icons.add_rounded,
            run: () async => onPlan(),
          )
        : link != null
        ? (label: 'Open the link', icon: Icons.open_in_new_rounded, run: open)
        : canCopy
        ? (label: 'Copy wish', icon: Icons.copy_rounded, run: copy)
        : null,
  );
}

/// Adds or edits something on your own Wish List. Returns true once saved.
Future<bool> editWish(
  BuildContext context,
  AppDatabase database, {
  HouseholdRecord? record,
}) async {
  final household = database.isHousehold;
  final login = household
      ? await database.readSetting(householdLoginKey) ?? ''
      : '';
  final shareNew = await loadWishesShareByDefault(database);
  if (!context.mounted) return false;
  final result = await showEditSheet<Map<String, String>>(
    context,
    builder: (_) => _WishEditor(
      login: login,
      share: shareNew && login.isNotEmpty,
      record: record,
      household: household,
    ),
  );
  if (result == null) return false;
  await database.saveRecord(
    RecordKind.wishes,
    result,
    id: record?.id,
    expected: record?.fields,
  );
  return true;
}

class _WishEditor extends StatefulWidget {
  const _WishEditor({
    required this.login,
    required this.share,
    required this.record,
    required this.household,
  });

  final String login;
  final bool share;
  final HouseholdRecord? record;
  final bool household;

  @override
  State<_WishEditor> createState() => _WishEditorState();
}

class _WishEditorState extends State<_WishEditor> {
  final _form = GlobalKey<FormState>();
  Map<String, String> get _fields => widget.record?.fields ?? const {};
  late final _title = TextEditingController(text: _fields['title']);
  late final _link = TextEditingController(text: _fields['link']);
  late final _notes = TextEditingController(text: _fields['notes']);
  late bool _shared = widget.record == null
      ? widget.household && widget.share
      : _fields['visibility'] == 'Household';

  @override
  void dispose() {
    _title.dispose();
    _link.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, {
      ..._fields,
      'title': _title.text.trim(),
      'link': _link.text.trim(),
      'notes': _notes.text.trim(),
      'addedBy': _shared ? widget.login : '',
      'visibility': _shared ? 'Household' : 'Private',
    });
  }

  @override
  Widget build(BuildContext context) => EditSheet(
    title: '${widget.record != null ? 'Edit' : 'Add'} wish',
    onSave: _submit,
    child: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'What would you like?',
            ),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Enter a name.' : null,
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _link,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Link (optional)'),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _notes,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Notes (optional)'),
          ),
          if (widget.household)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _shared,
              title: const Text('Share with household'),
              subtitle: Text(
                widget.login.isEmpty
                    ? 'Sync with GitHub before sharing.'
                    : 'The others can see it once they sync.',
              ),
              onChanged: widget.login.isEmpty
                  ? null
                  : (value) => setState(() => _shared = value),
            ),
        ],
      ),
    ),
  );
}

/// Adds a household member's wish to your own gifts, or says it's there.
class PlanWishButton extends StatelessWidget {
  const PlanWishButton({
    super.key,
    required this.wish,
    required this.planned,
    required this.onPlan,
  });

  final HouseholdRecord wish;
  final bool planned;
  final VoidCallback? onPlan;

  @override
  Widget build(BuildContext context) => planned
      ? Text('In your gifts', style: TextStyle(color: muted))
      : IconButton(
          tooltip: 'Add ${wish.fields['title']} to your gifts',
          icon: const Icon(Icons.add_rounded),
          onPressed: onPlan,
        );
}

/// A household member's wishes, each ready to add to your gifts.
class WishGroup extends StatelessWidget {
  const WishGroup({
    super.key,
    required this.wishes,
    required this.gifts,
    required this.name,
    required this.onPlan,
    this.canCopy = true,
  });

  final List<HouseholdRecord> wishes;

  /// What you're already getting them.
  final List<HouseholdRecord> gifts;
  final String name;
  final ValueChanged<HouseholdRecord>? onPlan;

  /// Off inside another panel, which would hide the note that it's copied.
  final bool canCopy;

  @override
  Widget build(BuildContext context) => SettingsGroup(
    children: [
      if (wishes.isEmpty)
        ListTile(
          title: const Text('Nothing on it yet'),
          subtitle: Text('What $name adds shows up here.'),
        ),
      for (final wish in wishes)
        ListTile(
          key: ValueKey('member-wish-${wish.id}'),
          leading: const PaintedTile('wish', size: 40),
          title: Text(wish.fields['title'] ?? ''),
          subtitle: switch ([
            for (final key in const ['notes', 'link'])
              if ((wish.fields[key] ?? '').isNotEmpty) wish.fields[key]!,
          ]) {
            final lines when lines.isNotEmpty => Text(lines.join('\n')),
            _ => null,
          },
          trailing: PlanWishButton(
            wish: wish,
            planned: isWishPlanned(wish, gifts),
            onPlan: onPlan == null ? null : () => onPlan!(wish),
          ),
          onTap: () => openWish(
            context,
            wish,
            list: '$name’s Wish List',
            planned: isWishPlanned(wish, gifts),
            onPlan: onPlan == null ? null : () => onPlan!(wish),
            canCopy: canCopy,
          ),
        ),
    ],
  );
}
