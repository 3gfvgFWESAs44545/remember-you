import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/shopping_database.dart';
import '../../log_error.dart';

const wishesShareByDefaultKey = 'wishesShareByDefault';

Future<bool> loadWishesShareByDefault(ShoppingDatabase database) async =>
    await database.readSetting(wishesShareByDefaultKey) == 'yes';

/// The settings for the Wish List.
class WishSettingsPage extends StatefulWidget {
  const WishSettingsPage({super.key, required this.database});

  final ShoppingDatabase database;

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
          );
        },
      ),
    ],
  );
}
