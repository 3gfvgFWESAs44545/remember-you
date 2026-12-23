import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import '../../log_error.dart';

/// The personal lists still on this phone while a household is open. Nothing
/// else in the app shows them, so this is where you bring them into the
/// household, delete them, or choose to keep them apart. Pops true once
/// they've changed.
class PersonalListsPage extends StatefulWidget {
  const PersonalListsPage({
    super.key,
    required this.personal,
    required this.household,
  });

  final AppDatabase personal;
  final AppDatabase household;

  @override
  State<PersonalListsPage> createState() => _PersonalListsPageState();
}

class _PersonalListsPageState extends State<PersonalListsPage> {
  late Future<PersonalLeftovers> _leftovers = _load();
  final _unticked = <int>{};
  bool _shopping = true;
  bool _working = false;

  Future<PersonalLeftovers> _load() =>
      widget.personal.leftoversBeside(widget.household);

  Future<void> _run(Future<void> Function() action, String done) async {
    if (_working) return;
    setState(() => _working = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      if (!mounted) return;
      Navigator.pop(context, true);
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (error, stack) {
      logError(error, stack);
      if (!mounted) return;
      setState(() {
        _working = false;
        _leftovers = _load();
      });
      messenger.showSnackBar(
        const SnackBar(
          content: Text('That didn’t work, so nothing was deleted. Try again.'),
        ),
      );
    }
  }

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _move(PersonalLeftovers left) async {
    final chosen = {
      for (final item in left.missing)
        if (!_unticked.contains(item.record.id)) item.record.id,
    };
    final dropped =
        left.missing.length -
        chosen.length +
        (_shopping ? 0 : left.shopping.length);
    if (dropped > 0 &&
        !await _confirm(
          'Delete what you didn’t tick?',
          '${_things(dropped)} you didn’t tick will be deleted from this '
              'phone. This can’t be undone.',
          'Move and delete',
        )) {
      return;
    }
    await _run(
      () => widget.personal.moveInto(
        widget.household,
        records: chosen,
        shopping: _shopping,
      ),
      chosen.isEmpty && (left.shopping.isEmpty || !_shopping)
          ? 'Your old lists are cleared.'
          : 'Moved into your household. Your old lists are cleared.',
    );
  }

  Future<void> _deleteAll(PersonalLeftovers left) async {
    final lost = left.missing.length + left.shopping.length;
    if (!await _confirm(
      'Delete your old lists?',
      'Everything in them will be deleted from this phone, including '
          '${_things(lost)} not in your household and any catch-ups you '
          'logged there. This can’t be undone. Your household stays as it is.',
      'Delete',
    )) {
      return;
    }
    await _run(
      widget.personal.clearPersonalLists,
      'Your old lists are cleared.',
    );
  }

  static String _things(int count) => count == 1 ? '1 thing' : '$count things';

  static String _kind(RecordKind kind) => switch (kind) {
    RecordKind.people => 'Person',
    RecordKind.occasions => 'Occasion',
    RecordKind.gifts => 'Gift idea',
    RecordKind.renewals => 'Life Admin',
    RecordKind.recommendations => 'Recommendation',
    RecordKind.tasks => 'Task',
    RecordKind.catchUp => 'Keep in touch',
    RecordKind.wishes => 'Wish',
  };

  static String _details(PersonalLeftover item) {
    final fields = item.record.fields;
    return [
      _kind(item.kind),
      if (item.kind != RecordKind.people) fields['person'] ?? '',
      if (item.kind == RecordKind.gifts) fields['occasion'] ?? '',
      if (fields['complete'] == 'yes') 'Done',
    ].where((part) => part.isNotEmpty).join(' · ');
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _leftovers,
    builder: (context, snapshot) {
      final left = snapshot.data;
      return SettingsScaffold(
        title: 'Your personal lists',
        children: [
          if (snapshot.hasError)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: OutlinedButton(
                onPressed: () => setState(() => _leftovers = _load()),
                child: const Text('Could not load your lists. Retry'),
              ),
            )
          else if (left == null)
            const LinearProgressIndicator()
          else if (left.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 18),
              child: Text('Nothing left here. Everything’s in your household.'),
            )
          else
            ..._body(left),
        ],
      );
    },
  );

  List<Widget> _body(PersonalLeftovers left) {
    final nothingMissing = left.missing.isEmpty && left.shopping.isEmpty;
    final ticked =
        left.missing
            .where((item) => !_unticked.contains(item.record.id))
            .length +
        (_shopping ? left.shopping.length : 0);
    return [
      const SizedBox(height: 14),
      Text(
        'These lists are on this phone from before you used the household. The '
        'rest of the app shows the household instead.',
        style: TextStyle(color: muted, height: 1.4),
      ),
      if (nothingMissing) ...[
        const SizedBox(height: 14),
        const Text('Everything in them is already in your household.'),
      ] else ...[
        const SettingsLabel('Not in your household'),
        SettingsGroup(
          children: [
            for (final item in left.missing)
              CheckboxListTile(
                key: ValueKey('leftover-${item.record.id}'),
                value: !_unticked.contains(item.record.id),
                title: Text(item.record.fields['title'] ?? ''),
                subtitle: Text(_details(item)),
                onChanged: _working
                    ? null
                    : (ticked) => setState(
                        () => ticked == true
                            ? _unticked.remove(item.record.id)
                            : _unticked.add(item.record.id),
                      ),
              ),
            if (left.shopping.isNotEmpty)
              CheckboxListTile(
                key: const ValueKey('leftover-shopping'),
                value: _shopping,
                title: const Text('Shopping list'),
                subtitle: Text(
                  left.shopping.length == 1
                      ? '1 item'
                      : '${left.shopping.length} items',
                ),
                onChanged: _working
                    ? null
                    : (ticked) => setState(() => _shopping = ticked == true),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          [
            if (left.covered > 0)
              '${left.covered} more won’t be added, because the '
                  'household already has them or they go with their person.',
            'Everyone in the household sees what you move in, except gifts '
                'marked Private surprise and anything else you’ve kept private. '
                'Those stay on this phone and aren’t in backups.',
          ].join('\n\n'),
          style: TextStyle(color: muted, height: 1.4),
        ),
      ],
      const SizedBox(height: 20),
      if (nothingMissing)
        FilledButton(
          onPressed: _working ? null : () => _move(left),
          child: const Text('Clear the old lists'),
        )
      else ...[
        FilledButton(
          onPressed: _working || ticked == 0 ? null : () => _move(left),
          child: Text('Move ${_things(ticked)} into the household'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _working ? null : () => _deleteAll(left),
          child: const Text('Delete them all'),
        ),
      ],
      const SizedBox(height: 8),
      TextButton(
        onPressed: _working
            ? null
            : () => _run(
                widget.personal.keepPersonalListsApart,
                'Kept separate. Find them in Household settings.',
              ),
        child: const Text('Keep them separate'),
      ),
      Text(
        'If you keep them, you’ll still be reminded about anything that’s only '
        'in them.',
        textAlign: TextAlign.center,
        style: TextStyle(color: muted, fontSize: 13),
      ),
    ];
  }
}
