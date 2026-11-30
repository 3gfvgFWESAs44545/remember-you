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
