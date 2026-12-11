import 'shopping_database.dart';

typedef ExtraTools = ({bool shopping, bool lifeAdmin});

const allExtraTools = (shopping: true, lifeAdmin: true);

enum OptionalList {
  recommendations(
    'Recommendations',
    'showRecommendations',
    'Suggestions from friends',
  ),
  tasks('Task List', 'showTaskList', 'To-dos with due dates and assignments'),
  catchUp(
    'Catch Up',
    'showCatchUp',
    'Visit history and reminders for people you know',
  ),
  wishes('Wish List', 'showWishList', 'Gift ideas for yourself');

  const OptionalList(this.label, this.setting, this.description);

  final String label;
  final String setting;
  final String description;
}

extension ExtraToolsSettings on ShoppingDatabase {
  Future<bool> recommendationsEnabled() async =>
      (await readOptionalLists()).contains(OptionalList.recommendations);

  Future<void> setRecommendationsEnabled(bool enabled) =>
      writeSetting('showRecommendations', enabled ? 'yes' : 'no');

  Future<Set<OptionalList>> readOptionalLists() async {
    final settings = await loadRecords(RecordKind.settings);
    return {
      for (final list in OptionalList.values)
        if (settings.any((row) => row.fields[list.setting] == 'yes')) list,
    };
  }

  Future<void> writeOptionalLists(Set<OptionalList> enabled) => transaction(
    () async {
      for (final list in OptionalList.values) {
        await writeSetting(list.setting, enabled.contains(list) ? 'yes' : 'no');
      }
    },
  );

  Future<ExtraTools> readExtraTools() async {
    final settings = await loadRecords(RecordKind.settings);
    return (
      shopping: !settings.any(
        (record) => record.fields['hideShoppingList'] == 'yes',
      ),
      lifeAdmin: !settings.any(
        (record) => record.fields['hideLifeAdmin'] == 'yes',
      ),
    );
  }

  Future<void> writeExtraTools(ExtraTools tools) => transaction(() async {
    await writeSetting('hideShoppingList', tools.shopping ? 'no' : 'yes');
    await writeSetting('hideLifeAdmin', tools.lifeAdmin ? 'no' : 'yes');
  });
}

/// Every list in the Lists area, in its default order.
enum AppList {
  shopping('Shopping', 'Aisles and reusable items'),
  tasks('Tasks', 'To-dos, repeats and assignments'),
  lifeAdmin('Life Admin', 'Renewals, steps and history'),
  catchUp('Catch Up', 'Visit history and nudges'),
  wishes('Wish List', 'Things you would like'),
  recommendations('Recommendations', 'Suggestions from friends');

  const AppList(this.label, this.description);

  final String label;
  final String description;

  OptionalList? get optionalList => switch (this) {
    tasks => OptionalList.tasks,
    catchUp => OptionalList.catchUp,
    wishes => OptionalList.wishes,
    recommendations => OptionalList.recommendations,
    shopping || lifeAdmin => null,
  };
}

extension AppListSettings on ShoppingDatabase {
  /// One on/off system for every list.
  Future<Set<AppList>> readEnabledLists() async {
    final optional = await readOptionalLists();
    final tools = await readExtraTools();
    return {
      for (final list in AppList.values)
        if (switch (list) {
          AppList.shopping => tools.shopping,
          AppList.lifeAdmin => tools.lifeAdmin,
          _ => optional.contains(list.optionalList),
        })
          list,
    };
  }

  Future<void> setListEnabled(AppList list, bool enabled) => switch (list) {
    AppList.shopping => writeSetting(
      'hideShoppingList',
      enabled ? 'no' : 'yes',
    ),
    AppList.lifeAdmin => writeSetting('hideLifeAdmin', enabled ? 'no' : 'yes'),
    _ => writeSetting(list.optionalList!.setting, enabled ? 'yes' : 'no'),
  };
}
