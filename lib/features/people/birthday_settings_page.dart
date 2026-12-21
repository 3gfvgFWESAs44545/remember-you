import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import '../reminders/notification_settings_page.dart';
import '../reminders/reminder_rules.dart';
import '../../log_error.dart';

const birthdaysShowAgeKey = 'birthdaysShowAge';

/// Describes reminder lead times, such as "2 weeks and 1 week before".
String reminderStagesLabel(List<int> stages) {
  if (stages.isEmpty) return 'No reminders';
  String one(int days) => switch (days) {
    0 => 'on the day',
    1 => '1 day before',
    7 => '1 week before',
    14 => '2 weeks before',
    30 => '30 days before',
    _ => '$days days before',
  };
  final parts = stages.map(one).toList();
  final text = parts.length == 1
      ? parts.single
      : '${parts.take(parts.length - 1).join(', ')} and ${parts.last}';
  return text[0].toUpperCase() + text.substring(1);
}

/// Birthday reminders and ages, opened from People settings.
class BirthdaySettingsPage extends StatefulWidget {
  const BirthdaySettingsPage({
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
  State<BirthdaySettingsPage> createState() => _BirthdaySettingsPageState();
}

class _BirthdaySettingsPageState extends State<BirthdaySettingsPage> {
  late var _settings = _load();
  bool _saving = false;

  Future<(bool, List<int>)> _load() async => (
    await widget.database.readSetting(birthdaysShowAgeKey) != 'no',
    parseReminderStages(
          await widget.reminderPreferences.readSetting(
            'reminderStages.birthdays',
          ),
        ) ??
        defaultReminderStages,
  );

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
          const SnackBar(content: Text('Could not save birthday settings.')),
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
      title: 'Birthday reminders',
      initial: current,
      inheritLabel: 'Use the default',
    );
    if (selected == null || !mounted) return;
    await _save(
      () => widget.reminderPreferences.writeSetting(
        'reminderStages.birthdays',
        selected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Birthday settings',
    children: [
      FutureBuilder(
        future: _settings,
        builder: (context, snapshot) {
          final settings = snapshot.data;
          if (settings == null) return const LinearProgressIndicator();
          final (showAges, stages) = settings;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsLabel('Reminders'),
              SettingsGroup(
                children: [
                  ListTile(
                    title: const Text('Remind me'),
                    subtitle: Text(reminderStagesLabel(stages)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _saving ? null : () => _editReminders(stages),
                  ),
                ],
              ),
              const SettingsLabel('On the People page'),
              SettingsGroup(
                children: [
                  SwitchListTile(
                    title: const Text('Show ages'),
                    subtitle: const Text('For example, “turns 34”'),
                    value: showAges,
                    onChanged: _saving
                        ? null
                        : (value) => _save(
                            () => widget.database.writeSetting(
                              birthdaysShowAgeKey,
                              value ? 'yes' : 'no',
                            ),
                          ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ],
  );
}
