import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/extra_tools.dart';
import '../../data/shopping_database.dart';
import '../../log_error.dart';

const catchUpDefaultDaysKey = 'catchUpDefaultDays';
const wishesShareByDefaultKey = 'wishesShareByDefault';

/// How often to catch up with someone new, in days.
Future<int> loadCatchUpDefaultDays(ShoppingDatabase database) async =>
    int.tryParse(await database.readSetting(catchUpDefaultDaysKey) ?? '') ?? 30;

Future<bool> loadWishesShareByDefault(ShoppingDatabase database) async =>
    await database.readSetting(wishesShareByDefaultKey) == 'yes';

/// The settings for Catch Up and Wish List.
class ListSettingsPage extends StatefulWidget {
  const ListSettingsPage({
    super.key,
    required this.database,
    required this.list,
  });

  final ShoppingDatabase database;
  final OptionalList list;

  @override
  State<ListSettingsPage> createState() => _ListSettingsPageState();
}

class _ListSettingsPageState extends State<ListSettingsPage> {
  late var _settings = _load();
  bool _saving = false;

  Future<(int, bool)> _load() async => (
    await loadCatchUpDefaultDays(widget.database),
    await loadWishesShareByDefault(widget.database),
  );

  Future<void> _save(String key, String value) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.database.writeSetting(key, value);
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save this setting.')),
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

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: '${widget.list.label} settings',
    children: [
      FutureBuilder(
        future: _settings,
        builder: (context, snapshot) {
          final settings = snapshot.data;
          if (settings == null) return const LinearProgressIndicator();
          final (days, share) = settings;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: switch (widget.list) {
              OptionalList.catchUp => [
                const SettingsLabel('New people'),
                SettingsGroup(
                  children: [
                    ListTile(
                      title: const Text('Catch up every'),
                      subtitle: const Text('You can change it for each person'),
                      trailing: DropdownButton<int>(
                        value: const [7, 14, 30, 60, 90].contains(days)
                            ? days
                            : 30,
                        underline: const SizedBox.shrink(),
                        items: [
                          for (final (value, label) in const [
                            (7, 'Week'),
                            (14, '2 weeks'),
                            (30, 'Month'),
                            (60, '2 months'),
                            (90, '3 months'),
                          ])
                            DropdownMenuItem(value: value, child: Text(label)),
                        ],
                        onChanged: _saving
                            ? null
                            : (value) => _save(
                                catchUpDefaultDaysKey,
                                '${value ?? 30}',
                              ),
                      ),
                    ),
                  ],
                ),
              ],
              OptionalList.wishes => [
                const SettingsLabel('Sharing'),
                SettingsGroup(
                  children: [
                    SwitchListTile(
                      title: const Text('Share new wishes with the household'),
                      subtitle: Text(
                        widget.database.sharedShopping
                            ? 'You can still keep one private when you add it'
                            : 'Used when you join a household',
                      ),
                      value: share,
                      onChanged: _saving
                          ? null
                          : (value) => _save(
                              wishesShareByDefaultKey,
                              value ? 'yes' : 'no',
                            ),
                    ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: Text(
                    'To send your list to someone, use Copy my list on the '
                    'Wish List page.',
                    style: TextStyle(color: muted),
                  ),
                ),
              ],
              _ => const [],
            },
          );
        },
      ),
    ],
  );
}
