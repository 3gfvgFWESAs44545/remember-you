import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import 'wish_settings_page.dart';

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
  final result = await showDialog<Map<String, String>>(
    context: context,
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
  Widget build(BuildContext context) => AlertDialog(
    title: Text('${widget.record != null ? 'Edit' : 'Add'} wish'),
    scrollable: true,
    content: Form(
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
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Save')),
    ],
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
