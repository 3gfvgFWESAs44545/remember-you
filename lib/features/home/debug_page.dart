import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/shopping_database.dart';
import '../planning/reminder_notifications.dart';
import '../../log_error.dart';

/// Debug tools (sample data, notification tests) only appear in debug runs
/// and in builds made with --dart-define=REMEMBER_YOU_DEBUG_TOOLS=true.
/// Release builds leave them out entirely.
const debugToolsEnabled =
    kDebugMode || bool.fromEnvironment('REMEMBER_YOU_DEBUG_TOOLS');

class DebugPage extends StatefulWidget {
  const DebugPage({
    super.key,
    required this.database,
    required this.notifications,
    required this.onDataChanged,
  });

  final ShoppingDatabase database;
  final ReminderNotifications notifications;
  final VoidCallback onDataChanged;

  @override
  State<DebugPage> createState() => _DebugPageState();
}

class _DebugPageState extends State<DebugPage> {
  bool _working = false;

  Future<void> _run(Future<String> Function() action) async {
    if (_working) return;
    setState(() => _working = true);
    String message;
    try {
      message = await action();
    } catch (error, stack) {
      logError(error, stack);
      message = 'The debug action could not finish. Try again.';
    }
    if (!mounted) return;
    setState(() => _working = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _addDummyData() => _run(() async {
    await widget.database.addDummyData();
    widget.onDataChanged();
    return 'Sample data is ready.';
  });

  Future<void> _confirmDelete(Set<DebugSection> sections, String label) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $label?'),
        content: const Text(
          'This removes both sample and real records in the selected sections from your personal workspace. It cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await widget.database.clearDebugSections(sections);
      widget.onDataChanged();
      return 'Deleted $label.';
    });
  }

  Future<void> _testNotification() => _run(() async {
    final delivered = await widget.notifications.showTestNotification();
    return delivered
        ? 'Test notification posted. Check your notification shade.'
        : 'Allow Remember You notifications in Android settings and try again.';
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Debug')),
    body: ColoredBox(
      color: paper,
      child: Center(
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
                child: ListTile(
                  leading: Icon(Icons.playlist_add_rounded, color: accent),
                  title: const Text('Add dummy data'),
                  subtitle: const Text(
                    'Sample people, birthdays, gifts, shopping and renewals.',
                  ),
                  onTap: _working ? null : _addDummyData,
                ),
              ),
              Card(
                child: ListTile(
                  leading: Icon(
                    Icons.notifications_active_outlined,
                    color: accent,
                  ),
                  title: const Text('Test notification'),
                  subtitle: Text(
                    ReminderNotifications.supported
                        ? 'Post a test notification now.'
                        : 'Available in the Android app.',
                  ),
                  onTap: _working || !ReminderNotifications.supported
                      ? null
                      : _testNotification,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Delete personal data',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Card(
                child: Column(
                  children: [
                    for (final section in DebugSection.values)
                      ListTile(
                        title: Text(section.label),
                        trailing: const Icon(Icons.delete_outline),
                        onTap: _working
                            ? null
                            : () => _confirmDelete({
                                section,
                              }, section.label.toLowerCase()),
                      ),
                    const Divider(height: 1),
                    ListTile(
                      title: const Text('Delete all data'),
                      trailing: Icon(
                        Icons.delete_forever_outlined,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      onTap: _working
                          ? null
                          : () => _confirmDelete(
                              DebugSection.values.toSet(),
                              'all personal records',
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
