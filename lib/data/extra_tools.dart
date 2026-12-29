import 'app_database.dart';

/// Whether Shopping and Life Admin are switched on, as chosen during setup.
typedef ExtraTools = ({bool shopping, bool lifeAdmin});

const allExtraTools = (shopping: true, lifeAdmin: true);

/// Every list in the Lists area, in its default order, with the setting that
/// switches it on or off.
enum AppList {
  shopping(
    'Shopping',
    'Aisles and reusable items',
    setting: 'hideShoppingList',
    onByDefault: true,
  ),
  tasks(
    'Tasks',
    'To-dos, repeats and assignments',
    setting: 'showTaskList',
    onByDefault: false,
  ),
  lifeAdmin(
    'Life Admin',
    'Renewals, steps and history',
    setting: 'hideLifeAdmin',
    onByDefault: true,
  ),
  wishes(
    'Wish List',
    'Things you would like',
    setting: 'showWishList',
    onByDefault: false,
  ),
  recommendations(
    'Recommendations',
    'Suggestions from friends',
    setting: 'showRecommendations',
    onByDefault: false,
  );

  const AppList(
    this.label,
    this.description, {
    required this.setting,
    required this.onByDefault,
  });

  final String label;
  final String description;

  /// The setting key. Lists that start on store `hide…: yes` to switch off;
  /// lists that start off store `show…: yes` to switch on.
  final String setting;
  final bool onByDefault;

  /// The lists that start switched off and are offered in Settings → Lists.
  static final optional = [
    for (final list in values)
      if (!list.onByDefault) list,
  ];

  /// Whether [saved] leaves the list on. The Wish List starts on in a
  /// household, as it's how the others know what to get you.
  bool isOn(String? saved, {bool household = false}) => onByDefault
      ? saved != 'yes'
      : saved == 'yes' ||
            (saved == null && household && this == AppList.wishes);

  String settingFor(bool on) => (onByDefault ? !on : on) ? 'yes' : 'no';
}

extension AppListSettings on AppDatabase {
  /// One on/off system for every list.
  Future<Set<AppList>> readEnabledLists() async {
    final settings = await readSettings();
    return {
      for (final list in AppList.values)
        if (list.isOn(settings[list.setting], household: isHousehold)) list,
    };
  }

  Future<void> setListEnabled(AppList list, bool enabled) =>
      writeSetting(list.setting, list.settingFor(enabled));

  /// Switches the optional lists in [enabled] on and the others off. Shopping
  /// and Life Admin are left as they are.
  Future<void> writeOptionalLists(Set<AppList> enabled) =>
      transaction(() async {
        for (final list in AppList.optional) {
          await setListEnabled(list, enabled.contains(list));
        }
      });

  Future<ExtraTools> readExtraTools() async {
    final enabled = await readEnabledLists();
    return (
      shopping: enabled.contains(AppList.shopping),
      lifeAdmin: enabled.contains(AppList.lifeAdmin),
    );
  }

  Future<void> writeExtraTools(ExtraTools tools) => transaction(() async {
    await setListEnabled(AppList.shopping, tools.shopping);
    await setListEnabled(AppList.lifeAdmin, tools.lifeAdmin);
  });
}
