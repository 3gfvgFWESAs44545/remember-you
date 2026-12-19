import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/data/extra_tools.dart';
import 'package:remember_you/data/shopping_database.dart';
import 'package:remember_you/features/home/home_page.dart';

void main() {
  test('every list opens its own area', () {
    for (final list in AppList.values) {
      expect(Area.forAppList(list).list, list);
    }
  });

  test(
    'lists switch on and off with the settings older builds wrote',
    () async {
      final database = ShoppingDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(database.close);
      await database.initialize();
      expect(await database.readEnabledLists(), {
        AppList.shopping,
        AppList.lifeAdmin,
      });

      await database.setListEnabled(AppList.shopping, false);
      await database.setListEnabled(AppList.tasks, true);
      expect(await database.readSetting('hideShoppingList'), 'yes');
      expect(await database.readSetting('showTaskList'), 'yes');
      expect(await database.readEnabledLists(), {
        AppList.tasks,
        AppList.lifeAdmin,
      });
      expect(await database.readExtraTools(), (
        shopping: false,
        lifeAdmin: true,
      ));
    },
  );
}
