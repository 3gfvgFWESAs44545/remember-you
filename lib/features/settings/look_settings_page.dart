import 'package:material_ui/material_ui.dart';

import '../../app/app_look.dart';
import '../../app/date_style.dart';
import '../../app/design.dart';
import '../../app/festive_art.dart';
import '../../app/palette.dart';
import '../../data/app_database.dart';
import 'theme_settings_page.dart';
import '../../log_error.dart';

/// Settings > App > Look: the theme, the home screen icon, festive cards and
/// dates.
class LookSettingsPage extends StatefulWidget {
  const LookSettingsPage({
    super.key,
    required this.database,
    this.switcher = const AppIconSwitcher(),
  });

  /// The device's own settings, shared by every workspace on it.
  final AppDatabase database;
  final AppIconSwitcher switcher;

  @override
  State<LookSettingsPage> createState() => _LookSettingsPageState();
}

class _LookSettingsPageState extends State<LookSettingsPage> {
  late var _look = loadAppLook(widget.database);
  bool _saving = false;

  Future<void> _save(AppLook look, {bool iconChanged = false}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await saveAppLook(widget.database, look);
      if (iconChanged) await widget.switcher.set(look.icon);
      if (iconChanged && mounted && widget.switcher.supported) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your icon will update in a moment.')),
        );
      }
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not change the look.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _look = loadAppLook(widget.database);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SettingsScaffold(
    title: 'Look',
    children: [
      FutureBuilder(
        future: _look,
        builder: (context, snapshot) {
          final look = snapshot.data;
          if (look == null) return const LinearProgressIndicator();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsLabel('Theme'),
              SettingsGroup(
                children: [
                  ListenableBuilder(
                    listenable: Listenable.merge([appTheme, appLook]),
                    builder: (context, _) => ListTile(
                      key: const ValueKey('open-theme'),
                      leading: const Icon(Icons.dark_mode_outlined),
                      title: const Text('Theme'),
                      subtitle: Text(
                        themeSummary(appTheme.value, appLook.value),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ThemeSettingsPage(database: widget.database),
                          ),
                        );
                        if (mounted) {
                          setState(() {
                            _look = loadAppLook(widget.database);
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SettingsLabel('App icon'),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: porcelain,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: rule),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
                  child: Column(
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth / 4;
                          return Wrap(
                            runSpacing: 18,
                            children: [
                              for (final colour in AppIconColour.values)
                                SizedBox(
                                  width: width,
                                  child: _IconChoice(
                                    colour: colour,
                                    selected: colour == look.icon,
                                    onTap: _saving || colour == look.icon
                                        ? null
                                        : () => _save((
                                            icon: colour,
                                            accent: look.accent,
                                            matchIcon: look.matchIcon,
                                          ), iconChanged: true),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      Text(
                        widget.switcher.supported
                            ? 'Your home screen icon updates in a moment.'
                            : 'The home screen icon changes on Android.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
              const SettingsLabel('Home'),
              SettingsGroup(
                children: [
                  ValueListenableBuilder(
                    valueListenable: festiveCards,
                    builder: (context, festive, _) => SwitchListTile(
                      key: const ValueKey('festive-cards'),
                      title: const Text('Festive cards'),
                      subtitle: Text(
                        festive
                            ? 'Dresses up birthdays and occasions around the app'
                            : 'Birthdays and occasions stay plain',
                      ),
                      value: festive,
                      onChanged: (on) async {
                        try {
                          await saveFestiveCards(widget.database, on);
                        } catch (error, stack) {
                          logError(error, stack);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Could not change the cards.'),
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SettingsLabel('Dates'),
              SettingsGroup(
                children: [
                  ValueListenableBuilder(
                    valueListenable: americanDates,
                    builder: (context, american, _) => SwitchListTile(
                      key: const ValueKey('american-dates'),
                      title: const Text('American dates'),
                      subtitle: Text(
                        american
                            ? 'Month first, like Dec 24, 2026'
                            : 'Day first, like 24 Dec 2026',
                      ),
                      value: american,
                      onChanged: (on) async {
                        try {
                          await saveAmericanDates(widget.database, on);
                        } catch (error, stack) {
                          logError(error, stack);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Could not change dates.'),
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SettingsLabel('Preview'),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: porcelain,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: rule),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Row(
                    children: [
                      AppIconPreview(colour: look.icon, size: 44),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: 'Remember You',
                                    style: TextStyle(
                                      color: ink,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  TextSpan(text: ' · now'),
                                ],
                              ),
                              style: TextStyle(color: muted, fontSize: 12.5),
                            ),
                            Text(
                              'Emma turns 34 on Tuesday',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ExcludeSemantics(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Text(
                              'Open',
                              style: TextStyle(
                                color: warmWhite,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.colour,
    required this.selected,
    required this.onTap,
  });

  final AppIconColour colour;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: '${colour.label} app icon',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(17),
                boxShadow: selected
                    ? [
                        BoxShadow(color: accent, spreadRadius: 5.5),
                        BoxShadow(color: porcelain, spreadRadius: 3),
                      ]
                    : null,
              ),
              child: AppIconPreview(colour: colour, size: 56),
            ),
            const SizedBox(height: 6),
            Text(
              colour.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? ink : muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
