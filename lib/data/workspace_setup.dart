import 'extra_tools.dart';
import 'occasion_calendar.dart';
import 'app_database.dart';

typedef SetupPerson = ({String name, DateTime? birthday});
typedef WorkspaceSetup = ({
  List<SetupPerson> people,
  Set<OccasionPreset> presets,
  DateTime? anniversary,
  ExtraTools tools,
});

Future<void> finishWorkspaceSetup(AppDatabase database, WorkspaceSetup setup) =>
    database.transaction(() async {
      final mode = database.isHousehold ? 'household' : 'personal';
      if (await database.readSetting('mode') == mode) return;

      final occasions = await database.loadRecords(RecordKind.occasions);
      if (database.isHousehold &&
          (occasions.isNotEmpty ||
              (await database.loadRecords(RecordKind.people)).isNotEmpty)) {
        // An existing offline household already has its own plans.
        await database.writeSetting('mode', mode);
        return;
      }

      for (final person in setup.people) {
        await database.saveRecord(RecordKind.people, {
          'title': person.name,
          if (person.birthday case final birthday?) 'date': dateValue(birthday),
        });
      }
      final existing = occasions
          .map((item) => item.fields['title']?.trim().toLowerCase())
          .toSet();
      final now = DateTime.now();
      for (final preset in setup.presets) {
        if (existing.contains(preset.title.toLowerCase())) continue;
        await database.saveRecord(RecordKind.occasions, {
          'title': preset.title,
          'occasionArt': preset.name,
          'date': dateValue(preset.nextDate(now)),
          'recurrence': preset.recurrence,
          'lead': '30 days before',
        });
      }
      if (setup.anniversary case final anniversary?
          when !existing.contains('our anniversary')) {
        await database.saveRecord(RecordKind.occasions, {
          'title': 'Our Anniversary',
          'date': dateValue(anniversary),
          'recurrence': 'Yearly',
          'lead': '30 days before',
        });
      }
      await database.writeExtraTools(setup.tools);
      await database.writeSetting('mode', mode);
    });
