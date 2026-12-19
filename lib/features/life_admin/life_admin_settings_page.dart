import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import '../people/birthday_settings_page.dart';
import 'life_admin_artwork.dart';
import 'life_admin_steps.dart';
import '../reminders/notification_settings_page.dart';
import '../reminders/reminder_rules.dart';
import '../../log_error.dart';

typedef _LifeAdminSettings = ({
  bool onHome,
  bool showCosts,
  List<int> stages,
  Map<String, List<String>> steps,
});

/// Settings that belong to the Life Admin list.
class LifeAdminSettingsPage extends StatefulWidget {
  const LifeAdminSettingsPage({
    super.key,
    required this.database,
    required this.reminderPreferences,
    this.onChanged,
  });

  final AppDatabase database;

  /// Reminder lead times live with the device's notification settings.
  final AppDatabase reminderPreferences;
  final Future<void> Function()? onChanged;

  @override
  State<LifeAdminSettingsPage> createState() => _LifeAdminSettingsPageState();
}

class _LifeAdminSettingsPageState extends State<LifeAdminSettingsPage> {
  late var _settings = _load();
  bool _saving = false;

  Future<_LifeAdminSettings> _load() async {
    final titles = <String>[...lifeAdminPresets.keys];
    for (final record in await widget.database.loadRecords(
      RecordKind.renewals,
    )) {
      final title = record.fields['title']?.trim() ?? '';
      if (title.isNotEmpty &&
          !titles.any((known) => known.toLowerCase() == title.toLowerCase())) {
        titles.add(title);
      }
    }
    final custom = await widget.database.readSetting(_customTypesKey);
    for (final title in (custom ?? '').split('\n')) {
      if (title.trim().isNotEmpty &&
          !titles.any((known) => known.toLowerCase() == title.toLowerCase())) {
        titles.add(title.trim());
      }
    }
    return (
      onHome: await widget.database.readSetting(lifeAdminOnHomeKey) != 'no',
      showCosts:
          await widget.database.readSetting(lifeAdminShowCostsKey) != 'no',
      stages:
          parseReminderStages(
            await widget.reminderPreferences.readSetting(
              'reminderStages.renewals',
            ),
          ) ??
          defaultReminderStages,
      steps: {
        for (final title in titles)
          title: await loadLifeAdminSteps(widget.database, title),
      },
    );
  }

  Future<void> _save(Future<void> Function() change) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await change();
      await widget.onChanged?.call();
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save Life Admin settings.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _settings = _load();
        });
      }
    }
  }

  Future<void> _editReminders(List<int> current) async {
    final selected = await showReminderStagesEditor(
      context,
      title: 'Life Admin warnings',
      initial: current,
      inheritLabel: 'Use the default',
    );
    if (selected == null || !mounted) return;
    await _save(
      () => widget.reminderPreferences.writeSetting(
        'reminderStages.renewals',
        selected,
      ),
    );
  }

  Future<void> _editSteps(String title, List<String> steps) async {
    final edited = await showLifeAdminStepsEditor(
      context,
      title: title,
      steps: steps,
    );
    if (edited == null || !mounted) return;
    await _save(() => saveLifeAdminSteps(widget.database, title, edited));
  }

  Future<void> _addType() async {
    final controller = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add a renewal type'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Name',
            hintText: 'For example, TV licence',
          ),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    final name = title?.trim() ?? '';
    if (name.isEmpty || !mounted) return;
    await _save(() async {
      final saved = await widget.database.readSetting(_customTypesKey);
      await widget.database.writeSetting(
        _customTypesKey,
        [if (saved != null && saved.isNotEmpty) saved, name].join('\n'),
      );
    });
    if (!mounted) return;
    await _editSteps(name, const []);
  }

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Life Admin settings',
    children: [
      FutureBuilder(
        future: _settings,
        builder: (context, snapshot) {
          final settings = snapshot.data;
          if (settings == null) return const LinearProgressIndicator();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsLabel('Warnings'),
              SettingsGroup(
                children: [
                  ListTile(
                    title: const Text('Warn me'),
                    subtitle: Text(reminderStagesLabel(settings.stages)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _saving
                        ? null
                        : () => _editReminders(settings.stages),
                  ),
                  SwitchListTile(
                    title: const Text('Show on Home'),
                    subtitle: const Text('Alongside occasions and birthdays'),
                    value: settings.onHome,
                    onChanged: _saving
                        ? null
                        : (value) => _save(
                            () => widget.database.writeSetting(
                              lifeAdminOnHomeKey,
                              value ? 'yes' : 'no',
                            ),
                          ),
                  ),
                ],
              ),
              const SettingsLabel('Money'),
              SettingsGroup(
                children: [
                  SwitchListTile(
                    title: const Text('Show costs'),
                    subtitle: const Text('And a total for the year'),
                    value: settings.showCosts,
                    onChanged: _saving
                        ? null
                        : (value) => _save(
                            () => widget.database.writeSetting(
                              lifeAdminShowCostsKey,
                              value ? 'yes' : 'no',
                            ),
                          ),
                  ),
                ],
              ),
              const SettingsLabel('Renewal types you use'),
              SettingsGroup(
                children: [
                  for (final MapEntry(key: title, value: steps)
                      in settings.steps.entries)
                    ListTile(
                      leading: LifeAdminArtwork(title: title, size: 36),
                      title: Text(title),
                      subtitle: Text(switch (steps.length) {
                        0 => 'No steps yet',
                        1 => '1 step',
                        final count => '$count steps',
                      }),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _saving ? null : () => _editSteps(title, steps),
                    ),
                  ListTile(
                    leading: Icon(Icons.add_rounded, color: accent),
                    title: Text(
                      'Add a renewal type',
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onTap: _saving ? null : _addType,
                  ),
                ],
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(
                  'Steps are copied onto an item each time it renews, so you '
                  'can tick them off. Changing them here doesn’t change items '
                  'already in progress.',
                  style: TextStyle(color: muted),
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}

const _customTypesKey = 'lifeAdminCustomTypes';

/// Lets someone rewrite, reorder and remove the steps for one type.
Future<List<String>?> showLifeAdminStepsEditor(
  BuildContext context, {
  required String title,
  required List<String> steps,
}) => Navigator.of(context).push<List<String>>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _StepsEditor(title: title, steps: steps),
  ),
);

class _StepsEditor extends StatefulWidget {
  const _StepsEditor({required this.title, required this.steps});

  final String title;
  final List<String> steps;

  @override
  State<_StepsEditor> createState() => _StepsEditorState();
}

class _StepsEditorState extends State<_StepsEditor> {
  late final _steps = [...widget.steps];
  final _newStep = TextEditingController();

  @override
  void dispose() {
    _newStep.dispose();
    super.dispose();
  }

  void _add() {
    final text = _newStep.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _steps.add(text);
      _newStep.clear();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${widget.title} steps'),
      actions: [
        TextButton(
          onPressed: () {
            final pending = _newStep.text.trim();
            Navigator.pop(context, [
              ..._steps,
              if (pending.isNotEmpty) pending,
            ]);
          },
          child: const Text('Save'),
        ),
      ],
    ),
    body: Column(
      children: [
        Expanded(
          child: ReorderableListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
            buildDefaultDragHandles: false,
            onReorderItem: (from, to) => setState(() {
              _steps.insert(to, _steps.removeAt(from));
            }),
            children: [
              for (final (index, step) in _steps.indexed)
                ListTile(
                  key: ValueKey('$index $step'),
                  leading: ReorderableDragStartListener(
                    index: index,
                    child: const Icon(Icons.drag_indicator_rounded),
                  ),
                  title: Text(step),
                  trailing: IconButton(
                    tooltip: 'Remove $step',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() => _steps.removeAt(index)),
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newStep,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'New step'),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Add step',
                  onPressed: _add,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
