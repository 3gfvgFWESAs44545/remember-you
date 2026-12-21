import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import '../../data/milestones.dart';
import '../people/birthday_settings_page.dart';
import '../reminders/notification_settings_page.dart';
import '../reminders/reminder_rules.dart';
import '../../log_error.dart';

/// Settings that belong to the Occasions area.
class OccasionSettingsPage extends StatefulWidget {
  const OccasionSettingsPage({
    super.key,
    required this.reminderPreferences,
    this.onChanged,
  });

  /// Reminder lead times live with the device's notification settings.
  final AppDatabase reminderPreferences;
  final Future<void> Function()? onChanged;

  @override
  State<OccasionSettingsPage> createState() => _OccasionSettingsPageState();
}

class _OccasionSettingsPageState extends State<OccasionSettingsPage> {
  late var _stages = _load();

  /// Reminder schedules for occasions and for milestones.
  Future<({List<int> occasions, List<int> milestones})> _load() async => (
    occasions:
        parseReminderStages(
          await widget.reminderPreferences.readSetting(
            'reminderStages.occasions',
          ),
        ) ??
        defaultReminderStages,
    milestones:
        parseReminderStages(
          await widget.reminderPreferences.readSetting(
            'reminderStages.milestones',
          ),
        ) ??
        defaultMilestoneReminderStages,
  );

  Future<void> _edit(String category, String title, List<int> current) async {
    final selected = await showReminderStagesEditor(
      context,
      title: title,
      initial: current,
      inheritLabel: 'Use the default',
    );
    if (selected == null || !mounted) return;
    try {
      await widget.reminderPreferences.writeSetting(
        'reminderStages.$category',
        selected,
      );
      await widget.onChanged?.call();
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save occasion settings.')),
        );
      }
    }
    if (mounted) {
      setState(() {
        _stages = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Occasion settings',
    children: [
      FutureBuilder(
        future: _stages,
        builder: (context, snapshot) {
          final stages = snapshot.data;
          if (stages == null) return const LinearProgressIndicator();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsLabel('Reminders'),
              SettingsGroup(
                children: [
                  ListTile(
                    title: const Text('Occasions'),
                    subtitle: Text(reminderStagesLabel(stages.occasions)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _edit(
                      'occasions',
                      'Occasion reminders',
                      stages.occasions,
                    ),
                  ),
                  ListTile(
                    key: const ValueKey('milestone-reminders'),
                    title: const Text('Milestones'),
                    subtitle: Text(reminderStagesLabel(stages.milestones)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _edit(
                      'milestones',
                      'Milestone reminders',
                      stages.milestones,
                    ),
                  ),
                ],
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(
                  'Each occasion keeps its own checklist. Open an occasion to '
                  'add or tick off steps. Add milestones, such as the day '
                  'someone graduated, from their page in People.',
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
