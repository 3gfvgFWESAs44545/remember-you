import 'extra_tools.dart';
import 'occasion_calendar.dart';
import 'app_database.dart';

typedef SetupPerson = ({String name, DateTime? birthday});
typedef WorkspaceSetup = ({
  List<SetupPerson> people,
  Set<OccasionPreset> presets,
  DateTime? anniversary,
  ExtraTools tools,

  /// Life Admin reminders to create, by title, with their next due date.
  Map<String, DateTime> lifeAdmin,
});

/// Where someone lives, which decides the occasions and Life Admin that
/// first-run setup suggests.
enum SetupRegion {
  uk('UK'),
  us('US');

  const SetupRegion(this.label);

  final String label;

  /// Ticked straight away when this region is chosen.
  List<OccasionPreset> get recommended => switch (this) {
    uk => const [
      OccasionPreset.christmas,
      OccasionPreset.easter,
      OccasionPreset.mothersDay,
      OccasionPreset.fathersDay,
      OccasionPreset.valentines,
    ],
    us => const [
      OccasionPreset.christmas,
      OccasionPreset.thanksgiving,
      OccasionPreset.usMothersDay,
      OccasionPreset.fathersDay,
      OccasionPreset.valentines,
    ],
  };

  /// Offered too, but left unticked.
  List<OccasionPreset> get more => switch (this) {
    uk => const [
      OccasionPreset.newYear,
      OccasionPreset.halloween,
      OccasionPreset.bonfireNight,
      OccasionPreset.boxingDay,
      OccasionPreset.stPatricks,
    ],
    us => const [
      OccasionPreset.easter,
      OccasionPreset.halloween,
      OccasionPreset.newYear,
      OccasionPreset.stPatricks,
    ],
  };

  /// The Life Admin presets that apply here. MOT and vehicle tax are UK only.
  bool offersLifeAdmin(String title) =>
      this == uk || !const {'MOT', 'Vehicle tax'}.contains(title);
}

/// Life Admin that happens once, such as a passport running out, rather than
/// every year.
String lifeAdminRecurrence(String title) =>
    const {
      'Passport expiry',
      'Broadband deal ends',
      'Mobile contract ends',
    }.contains(title)
    ? 'One-off'
    : 'Yearly';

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
      final renewals = {
        for (final item in await database.loadRecords(RecordKind.renewals))
          item.fields['title']?.trim().toLowerCase(),
      };
      for (final MapEntry(key: title, value: date) in setup.lifeAdmin.entries) {
        if (renewals.contains(title.toLowerCase())) continue;
        await database.saveRecord(RecordKind.renewals, {
          'title': title,
          'date': dateValue(date),
          'recurrence': lifeAdminRecurrence(title),
          'lead': '30 days before',
        });
      }
      await database.writeExtraTools(setup.tools);
      await database.writeSetting('mode', mode);
    });
