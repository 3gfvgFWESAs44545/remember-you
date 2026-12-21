import '../../data/milestones.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import '../life_admin/life_admin_artwork.dart';
import 'reminder_notifications.dart';
import 'reminder_rules.dart';
import '../../log_error.dart';

class NotificationSettingsPage extends StatefulWidget {
  const NotificationSettingsPage({
    super.key,
    required this.database,
    required this.notifications,
  });

  final AppDatabase database;
  final ReminderNotifications notifications;

  @override
  State<NotificationSettingsPage> createState() =>
      _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<NotificationSettingsPage> {
  final _categories = {
    'birthdays': 'Birthdays',
    'occasions': 'Occasions',
    'milestones': 'Milestones',
    'renewals': 'Life Admin default',
    for (final title in lifeAdminPresets.keys)
      renewalReminderTypes[title.toLowerCase()]!: title,
  };
  late var _settings = _load();
  bool _saving = false;

  Future<(bool, Map<String, List<int>>)> _load() async {
    final settings = <String, List<int>>{};
    for (final key in _categories.keys) {
      final stored = parseReminderStages(
        await widget.database.readSetting('reminderStages.$key'),
      );
      if (stored != null) settings[key] = stored;
    }
    return (await widget.notifications.enabled(), settings);
  }

  Future<void> _save(Future<void> Function() operation) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await operation();
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) _message('Could not update reminders. Try again.');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _settings = _load();
        });
      }
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _edit(String key, List<int> initial) async {
    final selected = await showReminderStagesEditor(
      context,
      title: _categories[key]!,
      initial: initial,
      inheritLabel: 'Reset to default',
    );
    if (selected == null || !mounted) return;
    await _save(() async {
      await widget.database.writeSetting('reminderStages.$key', selected);
      await widget.notifications.refresh();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: FutureBuilder(
      future: _settings,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: OutlinedButton(
              onPressed: () => setState(() {
                _settings = _load();
              }),
              child: const Text('Could not load settings. Retry'),
            ),
          );
        }
        final data = snapshot.data;
        if (data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final (enabled, settings) = data;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                18,
                12,
                18,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                Card(
                  child: SwitchListTile(
                    title: const Text('Phone reminders'),
                    subtitle: Text(
                      ReminderNotifications.supported
                          ? 'Alerts are scheduled for 9 am on your chosen days.'
                          : 'Choose your schedules here. Phone alerts are available on Android.',
                    ),
                    value: enabled,
                    onChanged: !ReminderNotifications.supported || _saving
                        ? null
                        : (value) => _save(() async {
                            final changed = await widget.notifications
                                .setEnabled(value);
                            if (!changed && mounted) {
                              _message(
                                'Allow notifications in Android settings and try again.',
                              );
                            }
                          }),
                  ),
                ),
                const SizedBox(height: 14),
                for (final entry in _categories.entries) ...[
                  if (entry.key == 'birthdays' || entry.key == 'carInsurance')
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 12, 4, 7),
                      child: Text(
                        entry.key == 'birthdays'
                            ? 'Default schedules'
                            : 'Life Admin types',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  Card(
                    child: ListTile(
                      title: Text(entry.value),
                      subtitle: Text(_scheduleLabel(entry.key, settings)),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: accent,
                      ),
                      onTap: _saving
                          ? null
                          : () =>
                                _edit(entry.key, _stages(entry.key, settings)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );

  List<int> _stages(String key, Map<String, List<int>> settings) =>
      settings[key] ??
      (renewalReminderTypes.containsValue(key) ? settings['renewals'] : null) ??
      (key == 'milestones'
          ? defaultMilestoneReminderStages
          : defaultReminderStages);

  String _scheduleLabel(String key, Map<String, List<int>> settings) {
    final stages = _stages(key, settings);
    if (settings[key] == null && renewalReminderTypes.containsValue(key)) {
      return 'Uses Life Admin default';
    }
    return stages.isEmpty
        ? 'Off'
        : stages
              .map((days) => days == 0 ? 'On the day' : '$days days before')
              .join(' · ');
  }
}

Future<String?> showReminderStagesEditor(
  BuildContext context, {
  required String title,
  required List<int> initial,
  required String inheritLabel,
}) => showDialog<String>(
  context: context,
  builder: (_) => _ReminderStagesEditor(
    title: title,
    initial: initial,
    inheritLabel: inheritLabel,
  ),
);

class _ReminderStagesEditor extends StatefulWidget {
  const _ReminderStagesEditor({
    required this.title,
    required this.initial,
    required this.inheritLabel,
  });

  final String title;
  final List<int> initial;
  final String inheritLabel;

  @override
  State<_ReminderStagesEditor> createState() => _ReminderStagesEditorState();
}

class _ReminderStagesEditorState extends State<_ReminderStagesEditor> {
  final _form = GlobalKey<FormState>();
  late final _days = TextEditingController(text: widget.initial.join(', '));
  bool _showCustom = false;
  static const _commonStages = [30, 14, 7, 3, 1, 0];

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  String get _typed =>
      _days.text.split(',').map((value) => value.trim()).join(',');

  void _toggleStage(int day, bool selected) {
    final stages = (parseReminderStages(_typed) ?? const <int>[]).toSet();
    if (selected) {
      stages.add(day);
    } else {
      stages.remove(day);
    }
    final sorted = stages.toList()..sort((a, b) => b.compareTo(a));
    setState(() => _days.text = sorted.join(', '));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tap each day you want an alert. Reminders stop when the plan is complete.',
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder(
            valueListenable: _days,
            builder: (context, _, _) {
              final picked = parseReminderStages(_typed) ?? const <int>[];
              final choices = {..._commonStages, ...picked}.toList()
                ..sort((a, b) => b.compareTo(a));
              return Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final day in choices)
                    FilterChip(
                      label: Text(switch (day) {
                        0 => 'On the day',
                        1 => '1 day before',
                        _ => '$day days before',
                      }),
                      selected: picked.contains(day),
                      onSelected: (selected) => _toggleStage(day, selected),
                    ),
                ],
              );
            },
          ),
          TextButton.icon(
            onPressed: () => setState(() => _showCustom = !_showCustom),
            icon: Icon(_showCustom ? Icons.expand_less : Icons.tune_outlined),
            label: Text(_showCustom ? 'Hide custom days' : 'Custom days'),
          ),
          if (_showCustom)
            TextFormField(
              controller: _days,
              decoration: const InputDecoration(
                labelText: 'Days before',
                hintText: '30, 14, 7',
                helperText:
                    'Separate days with commas. Use 0 for the due date.',
                helperMaxLines: 2,
              ),
              validator: (_) => _invalid ? 'Enter days from 0 to 365.' : null,
            ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.pop(context, 'inherit'),
            child: Text(widget.inheritLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'off'),
            child: const Text('Turn off this schedule'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_typed.isEmpty) {
            Navigator.pop(context, 'off');
            return;
          }
          if (!_invalid && _form.currentState!.validate()) {
            Navigator.pop(context, parseReminderStages(_typed)!.join(','));
          } else {
            setState(() => _showCustom = true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _form.currentState?.validate();
            });
          }
        },
        child: const Text('Save'),
      ),
    ],
  );

  bool get _invalid => _typed == 'off' || parseReminderStages(_typed) == null;
}
