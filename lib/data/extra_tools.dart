import 'shopping_database.dart';

typedef ExtraTools = ({bool shopping, bool lifeAdmin});

const allExtraTools = (shopping: true, lifeAdmin: true);

extension ExtraToolsSettings on ShoppingDatabase {
  Future<bool> recommendationsEnabled() async =>
      await readSetting('showRecommendations') == 'yes';

  Future<void> setRecommendationsEnabled(bool enabled) =>
      writeSetting('showRecommendations', enabled ? 'yes' : 'no');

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
