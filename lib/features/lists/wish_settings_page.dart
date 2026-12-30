import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import '../../log_error.dart';

const wishesShareByDefaultKey = 'wishesShareByDefault';

/// Whether a new wish starts shared. In a household it does until someone says
/// otherwise, since the list is there for the others to see.
Future<bool> loadWishesShareByDefault(AppDatabase database) async =>
    switch (await database.readSetting(wishesShareByDefaultKey)) {
      final saved? => saved == 'yes',
      null => database.isHousehold,
    };

/// The settings for the Wish List.
class WishSettingsPage extends StatefulWidget {
  const WishSettingsPage({super.key, required this.database});

  final AppDatabase database;

  @override
  State<WishSettingsPage> createState() => _WishSettingsPageState();
}

class _WishSettingsPageState extends State<WishSettingsPage> {
  late var _settings = _load();
  bool _saving = false;

  Future<bool> _load() => loadWishesShareByDefault(widget.database);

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
    title: 'Wish List settings',
    children: [
      FutureBuilder(
        future: _settings,
        builder: (context, snapshot) {
          final share = snapshot.data;
          if (share == null) return const LinearProgressIndicator();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsLabel('Sharing'),
              SettingsGroup(
                children: [
                  SwitchListTile(
                    title: const Text('Share new wishes with the household'),
                    subtitle: Text(
                      widget.database.isHousehold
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
                  'To send your wishes to someone, use Send a copy in the '
                  'Wish List’s ⋯ menu.',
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
