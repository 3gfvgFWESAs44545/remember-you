import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/shopping_database.dart';
import '../../data/task_repeat.dart';
import '../../log_error.dart';

/// The Task list's own settings: repeats, ticked-off tasks and defaults.
class TaskSettingsPage extends StatefulWidget {
  const TaskSettingsPage({super.key, required this.database});

  final ShoppingDatabase database;

  @override
  State<TaskSettingsPage> createState() => _TaskSettingsPageState();
}

class _TaskSettingsPageState extends State<TaskSettingsPage> {
  late var _preferences = loadTaskPreferences(widget.database);
  bool _saving = false;

  Future<void> _write(String key, String value) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.database.writeSetting(key, value);
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save task settings.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _preferences = loadTaskPreferences(widget.database);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Task list settings',
    children: [
      FutureBuilder(
        future: _preferences,
        builder: (context, snapshot) {
          final preferences = snapshot.data;
          if (snapshot.hasError) {
            return OutlinedButton(
              onPressed: () => setState(() {
                _preferences = loadTaskPreferences(widget.database);
              }),
              child: const Text('Could not load settings. Retry'),
            );
          }
          if (preferences == null) return const LinearProgressIndicator();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsLabel('Repeating tasks'),
              SettingsGroup(
                children: [
                  SwitchListTile(
                    title: const Text('Allow repeating tasks'),
                    subtitle: const Text(
                      'Each task gets a Repeat option: daily, weekly on set days, monthly, yearly or every few days.',
                    ),
                    value: preferences.allowRepeats,
                    onChanged: _saving
                        ? null
                        : (value) => _write(
                            tasksAllowRepeatsKey,
                            value ? 'yes' : 'no',
                          ),
                  ),
                  if (preferences.allowRepeats)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Next one is counted from',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SegmentedButton<bool>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: false,
                                label: Text('Its due date'),
                              ),
                              ButtonSegment(
                                value: true,
                                label: Text('The day I tick it'),
                              ),
                            ],
                            selected: {preferences.repeatFromDone},
                            onSelectionChanged: _saving
                                ? null
                                : (value) => _write(
                                    tasksRepeatFromKey,
                                    value.single ? 'done' : 'due',
                                  ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SettingsLabel('Ticked-off tasks'),
              RadioGroup<TaskDoneStyle>(
                groupValue: preferences.done,
                onChanged: (value) {
                  if (value != null && !_saving) {
                    _write(tasksDoneKey, value.name);
                  }
                },
                child: const SettingsGroup(
                  children: [
                    RadioListTile(
                      value: TaskDoneStyle.keep,
                      title: Text('Keep them on the list'),
                      subtitle: Text('Struck through until you clear them'),
                    ),
                    RadioListTile(
                      value: TaskDoneStyle.hideAfterDay,
                      title: Text('Hide after a day'),
                    ),
                    RadioListTile(
                      value: TaskDoneStyle.section,
                      title: Text('Move to “Ticked off”'),
                      subtitle: Text('Tucked away at the bottom'),
                    ),
                  ],
                ),
              ),
              const SettingsLabel('Defaults for new tasks'),
              SettingsGroup(
                children: [
                  ListTile(
                    title: const Text('Sort by'),
                    trailing: DropdownButton<TaskSort>(
                      value: preferences.sort,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(
                          value: TaskSort.due,
                          child: Text('Due date'),
                        ),
                        DropdownMenuItem(
                          value: TaskSort.newest,
                          child: Text('Newest first'),
                        ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) => _write(
                              tasksSortKey,
                              value == TaskSort.newest ? 'newest' : 'due',
                            ),
                    ),
                  ),
                  if (widget.database.sharedShopping)
                    SwitchListTile(
                      title: const Text('Assign new tasks to me'),
                      value: preferences.assignToMe,
                      onChanged: _saving
                          ? null
                          : (value) =>
                                _write(tasksAssignKey, value ? 'me' : 'none'),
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
