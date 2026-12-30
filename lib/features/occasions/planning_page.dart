import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'gift_idea_flow.dart';
import 'gift_art.dart';
import '../life_admin/life_admin_artwork.dart';
import '../life_admin/life_admin_settings_page.dart';
import '../life_admin/life_admin_steps.dart';
import 'occasion_settings_page.dart';
import '../reminders/notification_settings_page.dart';
import '../reminders/reminder_rules.dart';
import 'occasion_art.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/painted_tile.dart';
import '../../app/date_style.dart';
import '../../app/design.dart';
import '../../app/festive_art.dart';
import '../../app/palette.dart';
import '../../app/quick_add.dart';
import '../../app/list_filter_button.dart';
import '../../app/list_menu.dart';
import '../../data/occasion_calendar.dart';
import '../../data/milestones.dart';
import '../../data/app_database.dart';
import 'occasion_plan_page.dart';
import 'occasion_history_page.dart' show PlanHistoryEntry, giftsByPerson;
import '../../data/birthday_dates.dart';
import '../../data/extra_tools.dart';
import '../../data/list_sort.dart';
import '../people/people_page.dart' show PersonPage;
import '../people/milestone_editor.dart';
import '../people/birthday_settings_page.dart';
import '../../log_error.dart';
import '../../data/occasion_gift_people.dart';
import '../../data/occasion_plans.dart';
import '../../data/occasion_rollover.dart';
import '../../data/task_assignment.dart';
import '../lists/assignee.dart';
import '../lists/list_copy.dart';
import '../lists/list_options.dart';

export '../../data/occasion_calendar.dart' show dateValue;

part 'planning_life_admin.dart';
part 'planning_gifts.dart';
part 'planning_occasions.dart';
part 'planning_record_editor.dart';

typedef Field = ({
  String key,
  String label,
  bool required,
  bool date,
  List<String> choices,
  RecordKind? relation,
  DateTime? after,
});

Field field(
  String key,
  String label, {
  bool required = false,
  bool date = false,
  List<String> choices = const [],
  RecordKind? relation,
  DateTime? after,
}) => (
  key: key,
  label: label,
  required: required,
  date: date,
  choices: choices,
  relation: relation,
  after: after,
);

Uri? _webLink(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      !{'https', 'http'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

const _renewalTerms = [
  ('provider', 'Provider'),
  ('cost', 'Amount paid'),
  ('reference', 'Reference'),
  ('link', 'Link'),
  ('notes', 'Notes'),
];

Map<String, String> _renewalSnapshot(Map<String, String> fields) => {
  for (final (key, _) in _renewalTerms)
    if (fields[key] case final String value when value.isNotEmpty) key: value,
};

typedef _PlanningList = ({
  List<HouseholdRecord> records,
  List<_OccasionEntry> occasions,
  Map<int, HouseholdRecord> people,
});

typedef _OccasionEntry = ({
  HouseholdRecord record,
  DateTime? date,
  OccasionArt art,
  OccasionProgress progress,
  bool personBirthday,
});

class PlanningPage extends StatefulWidget {
  const PlanningPage({
    super.key,
    required this.database,
    required this.kind,
    required this.title,
    required this.icon,
    required this.tint,
    this.onRecordsChanged,
    this.reminderPreferences,
    this.openOccasionId,
    this.openRenewalId,
    this.openPersonId,
    this.openBirthdayId,
    this.giftRecipient,
    this.addOnOpen = false,
    this.showAddButton = true,
    this.showAppBar = true,
  });

  final AppDatabase database;
  final RecordKind kind;
  final String title;
  final IconData icon;
  final Color tint;
  final Future<void> Function()? onRecordsChanged;
  final AppDatabase? reminderPreferences;
  final int? openOccasionId;
  final int? openRenewalId;
  final int? openPersonId;
  final int? openBirthdayId;
  final HouseholdRecord? giftRecipient;
  final bool addOnOpen;
  final bool showAddButton;
  final bool showAppBar;

  @override
  State<PlanningPage> createState() => _PlanningPageState();
}

class _PlanningPageState extends State<PlanningPage> {
  /// setState for the parts of this screen kept in other files.
  void _update(VoidCallback change) => setState(change);

  late var _records = _loadList();
  bool _saving = false;
  _RenewalFilter _renewalFilter = _RenewalFilter.all;
  _OccasionFilter _occasionFilter = _OccasionFilter.all;
  _GiftFilter _giftFilter = _GiftFilter.all;
  bool _showAges = true;
  bool _showCosts = true;
  ListSort _renewalSort = ListSort.due;
  Map<int, List<OccasionTask>> _steps = {};
  HouseholdRoster _roster = HouseholdRoster.none;
  final _giftSearch = TextEditingController();
  StreamSubscription<void>? _sharedChanges;

  Future<_PlanningList> _loadList() async {
    if (widget.kind == RecordKind.occasions) {
      // People's birthdays live on the People tab. Birthdays saved as
      // occasions stay here with the other occasions.
      return (
        records: const <HouseholdRecord>[],
        occasions: [
          for (final entry in await _loadOccasions())
            if (!entry.personBirthday) entry,
        ],
        people: const <int, HouseholdRecord>{},
      );
    }
    if (widget.kind == RecordKind.people) {
      _showAges =
          await widget.database.readSetting(birthdaysShowAgeKey) != 'no';
    }
    final records = await widget.database.loadRecords(widget.kind);
    if (widget.kind == RecordKind.renewals) {
      _showCosts =
          await widget.database.readSetting(lifeAdminShowCostsKey) != 'no';
      _renewalSort = await widget.database.readListSort(AppList.lifeAdmin);
      _roster = await loadHouseholdRoster(widget.database);
      _steps = {
        for (final record in records)
          record.id: await lifeAdminStepsFor(widget.database, record.fields),
      };
    }
    final people = widget.kind == RecordKind.gifts
        ? await widget.database.loadRecords(RecordKind.people)
        : const <HouseholdRecord>[];
    return (
      records: records,
      // Birthdays saved as occasions before the Birthdays area existed.
      occasions: widget.kind == RecordKind.people
          ? [
              for (final entry in await _loadOccasions())
                if (!entry.personBirthday && entry.art == OccasionArt.birthday)
                  entry,
            ]
          : const <_OccasionEntry>[],
      people: {for (final person in people) person.id: person},
    );
  }

  QuickAddTarget _quickAddTarget() {
    if (widget.openRenewalId != null || widget.openPersonId != null) {
      return const QuickAddTarget();
    }
    return switch (widget.kind) {
      RecordKind.gifts => QuickAddTarget(
        forName: widget.giftRecipient?.fields['title'],
        onGift: _addRecord,
      ),
      RecordKind.occasions => QuickAddTarget(
        primaryLabel: 'Add an occasion',
        onPrimary: _addRecord,
      ),
      RecordKind.renewals => QuickAddTarget(
        primaryLabel: 'Add a Life Admin item',
        onPrimary: _addRecord,
      ),
      RecordKind.people => QuickAddTarget(
        primaryLabel: 'Add a birthday',
        onPrimary: _addRecord,
      ),
      _ => const QuickAddTarget(),
    };
  }

  @override
  void initState() {
    super.initState();
    QuickAdd.register(this, _quickAddTarget);
    if (widget.addOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _addRecord();
      });
    }
    _sharedChanges = widget.database.sharedUpdates.listen((_) {
      if (mounted) {
        setState(() {
          _records = _loadList();
        });
      }
    });
  }

  @override
  void dispose() {
    QuickAdd.unregister(this);
    _sharedChanges?.cancel();
    _giftSearch.dispose();
    super.dispose();
  }

  String get _singular => switch (widget.kind) {
    RecordKind.people => 'person',
    RecordKind.occasions => 'occasion',
    RecordKind.gifts => 'gift idea',
    RecordKind.renewals => 'reminder',
    RecordKind.recommendations ||
    RecordKind.tasks ||
    RecordKind.catchUp ||
    RecordKind.wishes => throw StateError('This kind does not use the planner'),
  };

  String get _introduction => switch (widget.kind) {
    RecordKind.people => 'Everyone you celebrate',
    RecordKind.occasions => 'Plan ahead for dates that matter',
    RecordKind.gifts => 'Ideas, budgets and surprises',
    RecordKind.renewals => 'Renewals and what’s due',
    RecordKind.recommendations ||
    RecordKind.tasks ||
    RecordKind.catchUp ||
    RecordKind.wishes => throw StateError('This kind does not use the planner'),
  };

  List<Field> get _fields => _fieldsFor(widget.kind);

  List<Field> _fieldsFor(RecordKind kind) => [
    field(
      'title',
      kind == RecordKind.people ? 'Name' : 'Title',
      required: true,
    ),
    ...switch (kind) {
      RecordKind.people => [
        field('date', 'Birthday', date: true),
        field('relationship', 'Relationship'),
        field('interests', 'Interests'),
      ],
      RecordKind.occasions => [
        field('person', 'Person', relation: RecordKind.people),
        field('date', 'Next occurrence', date: true, required: true),
        field(
          'recurrence',
          'Repeats',
          choices: ['Yearly', 'One-off', ...OccasionPreset.calendarRules.keys],
        ),
        field(
          'lead',
          'Remind me',
          choices: [
            '7 days before',
            '14 days before',
            '30 days before',
            'On the day',
          ],
        ),
      ],
      RecordKind.gifts => [
        field('person', 'Recipient', relation: RecordKind.people),
        field('occasion', 'Occasion', relation: RecordKind.occasions),
        field('cost', 'Budget or price'),
        field('shop', 'Shop'),
        field(
          'status',
          'Status',
          choices: ['Idea', 'To buy', 'Bought', 'Given'],
        ),
        field(
          'visibility',
          'Visibility',
          choices: ['Private surprise', 'Household'],
        ),
        field('link', 'Link'),
      ],
      RecordKind.renewals => [
        field('date', 'Next due date', date: true, required: true),
        field(
          'recurrence',
          'Repeats',
          choices: [
            'Yearly',
            'Monthly',
            'Quarterly',
            'Every six months',
            'Custom',
            'One-off',
          ],
        ),
        field(
          'lead',
          'Remind me',
          choices: [
            '30 days before',
            '14 days before',
            '7 days before',
            'On the day',
          ],
        ),
        field('provider', 'Provider'),
        field('cost', 'Amount paid'),
        field('reference', 'Reference'),
        field('link', 'Link'),
        field('person', 'Assigned to', relation: RecordKind.people),
        field('visibility', 'Visibility', choices: ['Private', 'Household']),
      ],
      RecordKind.recommendations ||
      RecordKind.tasks ||
      RecordKind.catchUp ||
      RecordKind.wishes => throw StateError(
        'This kind does not use the planner',
      ),
    },
    field('notes', 'Notes'),
  ];

  Future<void> _change(Future<void> Function() operation) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await operation();
      if (mounted) {
        setState(() {
          _records = _loadList();
        });
      }
      await widget.onRecordsChanged?.call();
    } on StaleRecordException {
      if (mounted) {
        setState(() {
          _records = _loadList();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'This record changed while it was open. Review the latest version before trying again.',
            ),
          ),
        );
      }
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save your changes. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit([HouseholdRecord? record, String? template]) async {
    if (record != null &&
        widget.kind == RecordKind.occasions &&
        isMilestone(record.fields)) {
      final saved = await editMilestone(
        context,
        widget.database,
        milestone: record,
        reminderPreferences: widget.reminderPreferences,
      );
      if (saved && mounted) {
        await widget.onRecordsChanged?.call();
        setState(() {
          _records = _loadList();
        });
      }
      return;
    }
    final preset = OccasionPreset.values
        .where((item) => item.title == template)
        .firstOrNull;
    final recipient = widget.giftRecipient;
    final values = widget.kind == RecordKind.gifts && record == null
        ? await _showGiftIdea(recipient: recipient)
        : await _showEditor(
            record == null ? 'Add $_singular' : 'Edit $_singular',
            _fields.where((field) => field.key != 'lead').toList(),
            record?.fields ??
                {
                  'title': ?template,
                  if (widget.kind == RecordKind.occasions && template != null)
                    'occasionArt': OccasionArt.forTitle(template).name,
                  if (recipient != null) ...{
                    'person': recipient.fields['title']!,
                    'personId': '${recipient.id}',
                  },
                  if (preset != null) ...{
                    'date': dateValue(preset.nextDate(DateTime.now())),
                    'recurrence': preset.recurrence,
                  },
                },
            schedule: widget.kind == RecordKind.gifts
                ? null
                : (fields) => reminderStages(
                    widget.reminderPreferences ?? widget.database,
                    widget.kind,
                    fields,
                  ),
            canDelete: record != null && widget.kind == RecordKind.gifts,
            gift: widget.kind == RecordKind.gifts,
          );
    if (values == null || !mounted) return;
    if (values['__delete'] == 'yes' && record != null) {
      await _delete(record);
      return;
    }
    await _change(
      () => widget.database.transaction(() async {
        if (widget.kind == RecordKind.gifts) {
          if (record != null &&
              values.containsKey('birthdayGiftYear') &&
              (values['personId'] != record.fields['personId'] ||
                  values['occasion'] != record.fields['occasion'] ||
                  (values['occasionId'] ?? '').isNotEmpty)) {
            values.remove('birthdayGiftYear');
            values.remove('occasionDate');
            if (values['occasion'] == record.fields['occasion'] &&
                (values['occasionId'] ?? '').isEmpty) {
              values.remove('occasion');
            }
          }
          if (values['occasionId'] != record?.fields['occasionId']) {
            values.remove('occasionOccurrence');
            values.remove('occasionDate');
            final id = int.tryParse(values['occasionId'] ?? '');
            if (id != null) {
              final occasion = (await widget.database.loadRecords(
                RecordKind.occasions,
              )).where((record) => record.id == id).firstOrNull;
              if (occasion == null) throw const StaleRecordException();
              values.addAll(giftOccasionFields(occasion));
            }
          }
          if (int.tryParse(values['personId'] ?? '') case final int id
              when values['personId'] != record?.fields['personId']) {
            final person = (await widget.database.loadRecords(
              RecordKind.people,
            )).where((record) => record.id == id).firstOrNull;
            if (person == null) throw const StaleRecordException();
            values['person'] = person.fields['title']!;
            if (record == null && values.containsKey('birthdayGiftYear')) {
              final birthday = birthdayPlanDate(person, DateTime.now());
              if (birthday == null ||
                  dateValue(birthday) != values['occasionDate']) {
                throw const StaleRecordException();
              }
            }
          }
        }
        // A finished one-off occasion given another date is on again.
        if (widget.kind == RecordKind.occasions &&
            values['complete'] == 'yes' &&
            (values['date'] != record?.fields['date'] ||
                values['recurrence'] != record?.fields['recurrence'])) {
          values['complete'] = '';
        }
        await widget.database.saveRecord(
          widget.kind,
          values,
          id: record?.id,
          expected: record?.fields,
        );
      }),
    );
  }

  Future<void> _addRecord() async {
    final isRenewal = widget.kind == RecordKind.renewals;
    if (isRenewal) {
      final template = await showModalBottomSheet<String>(
        context: context,
        useRootNavigator: true,
        showDragHandle: true,
        isScrollControlled: true,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .8,
        ),
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Text(
                'Add a Life Admin reminder',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              ListTile(
                leading: const Icon(Icons.add_circle_outline),
                title: const Text('Custom reminder'),
                onTap: () => Navigator.pop(context, ''),
              ),
              for (final title in _templates)
                ListTile(
                  leading: LifeAdminArtwork(title: title),
                  title: Text(title),
                  onTap: () => Navigator.pop(context, title),
                ),
            ],
          ),
        ),
      );
      if (mounted && template != null) {
        await _edit(null, template.isEmpty ? null : template);
      }
    } else if (widget.kind != RecordKind.occasions) {
      await _edit();
    } else {
      await _pickOccasion();
    }
  }

  Future<Map<String, String>?> _showEditor(
    String title,
    List<Field> fields,
    Map<String, String> values, {
    Future<List<int>> Function(Map<String, String>)? schedule,
    bool canDelete = false,
    bool gift = false,
  }) async {
    final kinds = fields.map((field) => field.relation).nonNulls.toSet();
    final linked = <RecordKind, List<HouseholdRecord>>{};
    try {
      for (final kind in kinds) {
        linked[kind] = gift && kind == RecordKind.people
            ? await widget.database.loadPeopleToBuyFor()
            : await widget.database.loadRecords(kind);
      }
    } catch (error, stack) {
      logError(error, stack);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load linked records. Try again.'),
          ),
        );
      }
      return null;
    }
    if (!mounted) return null;
    return showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _RecordEditor(
        title: title,
        fields: fields,
        initial: values,
        linked: linked,
        household: widget.database.isHousehold,
        schedule: schedule,
        canDelete: canDelete,
      ),
    );
  }

  List<String> get _templates => switch (widget.kind) {
    RecordKind.occasions => [
      'Anniversary',
      ...OccasionPreset.values.map((item) => item.title),
    ],
    RecordKind.renewals => lifeAdminPresets.keys.toList(),
    _ => const [],
  };

  Future<void> _delete(HouseholdRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Delete ${isMilestone(record.fields) ? 'milestone' : _singular}?',
        ),
        content: Text(record.fields['title']!),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _change(
      () => widget.database.deleteRecord(
        widget.kind,
        record.id,
        expected: record.fields,
      ),
    );
  }

  String _subtitle(BuildContext context, Map<String, String> values) {
    final date = DateTime.tryParse(values['date'] ?? '');
    final due = date == null
        ? ''
        : MaterialLocalizations.of(context).formatMediumDate(date);
    final lead = int.tryParse((values['lead'] ?? '').split(' ').first) ?? 0;
    final now = DateUtils.dateOnly(DateTime.now());
    final dated =
        widget.kind == RecordKind.renewals ||
        widget.kind == RecordKind.occasions;
    final status = values['complete'] == 'yes'
        ? 'Completed'
        : widget.kind == RecordKind.renewals &&
              date != null &&
              date.isBefore(now)
        ? 'Overdue'
        : dated &&
              date != null &&
              !date.isAfter(DateTime(now.year, now.month, now.day + lead))
        ? 'Coming up'
        : '';
    return [
      due,
      status,
      for (final key in [
        'relationship',
        'person',
        'status',
        'visibility',
        'provider',
        'cost',
      ])
        values[key] ?? '',
    ].where((value) => value.isNotEmpty).join(' · ');
  }

  Widget _recordDetail(Field field, String value) {
    final link = field.key == 'link' ? _webLink(value) : null;
    if (link != null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () async {
            var opened = false;
            try {
              opened = await launchUrl(
                link,
                mode: LaunchMode.externalApplication,
              );
            } catch (_) {
              // Leave the saved link available if no browser handles it.
            }
            if (!opened && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Could not open this link.')),
              );
            }
          },
          icon: const Icon(Icons.open_in_new, size: 16),
          label: Text(link.host),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text('${field.label}: $value'),
    );
  }

  @override
  Widget build(BuildContext context) =>
      switch ((widget.openOccasionId, widget.openBirthdayId)) {
        (final int id, _) => _occasionPlan(id),
        (_, final int id) => _birthdayPlan(id),
        _ => _buildList(context),
      };

  Widget _buildList(BuildContext context) => Scaffold(
    appBar: !widget.showAppBar
        ? null
        : AppBar(
            title: Text(switch (widget.kind) {
              RecordKind.renewals when widget.openRenewalId != null =>
                'Renewal details',
              RecordKind.people when widget.openPersonId != null =>
                'Person details',
              _ => widget.title,
            }),
          ),
    body: FutureBuilder(
      future: _records,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: OutlinedButton(
              onPressed: () => setState(() {
                _records = _loadList();
              }),
              child: const Text('Could not load records. Retry'),
            ),
          );
        }
        final list = snapshot.data;
        if (list == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final renewalId = widget.openRenewalId;
        final detailId = renewalId ?? widget.openPersonId;
        final giftScope = widget.giftRecipient;
        final recipient = list.people[giftScope?.id];
        final recipientName = recipient?.fields['title'];
        final normalizedName = recipientName?.trim().toLowerCase();
        final nameIsUnique =
            normalizedName != null &&
            normalizedName.isNotEmpty &&
            list.people.values
                    .where(
                      (person) =>
                          person.fields['title']?.trim().toLowerCase() ==
                          normalizedName,
                    )
                    .length ==
                1;
        final sorted =
            list.records.where((record) {
              if (detailId != null) return record.id == detailId;
              if (giftScope == null) return true;
              final savedId = record.fields['personId'];
              if (savedId != null && savedId.isNotEmpty) {
                return savedId == '${giftScope.id}';
              }
              return nameIsUnique &&
                  record.fields['person']?.trim().toLowerCase() ==
                      normalizedName;
            }).toList()..sort((left, right) {
              final byDone = (left.fields['complete'] ?? '').compareTo(
                right.fields['complete'] ?? '',
              );
              if (byDone != 0) return byDone;
              if (widget.kind == RecordKind.renewals &&
                  _renewalSort == ListSort.due) {
                return (left.fields['date'] ?? '').compareTo(
                  right.fields['date'] ?? '',
                );
              }
              if (widget.kind == RecordKind.people) {
                final now = DateTime.now();
                final a = _nextBirthday(left, now);
                final b = _nextBirthday(right, now);
                if (a != null && b != null && a != b) return a.compareTo(b);
                if ((a == null) != (b == null)) return a == null ? 1 : -1;
              }
              return left.fields['title']!.toLowerCase().compareTo(
                right.fields['title']!.toLowerCase(),
              );
            });
        final today = DateUtils.dateOnly(DateTime.now());
        final horizon = DateTime(today.year, today.month, today.day + 60);
        final overdue = <HouseholdRecord>[];
        final upcoming = <HouseholdRecord>[];
        if (widget.kind == RecordKind.renewals) {
          for (final record in sorted) {
            if (record.fields['complete'] == 'yes') continue;
            final date = DateTime.tryParse(record.fields['date'] ?? '');
            if (date == null) continue;
            if (date.isBefore(today)) {
              overdue.add(record);
            } else if (!date.isAfter(horizon)) {
              upcoming.add(record);
            }
          }
        }
        final query = _giftSearch.text.trim().toLowerCase();
        final visible = switch (widget.kind) {
          RecordKind.renewals => switch (_renewalFilter) {
            _RenewalFilter.all => sorted,
            _RenewalFilter.upcoming => upcoming,
            _RenewalFilter.overdue => overdue,
          },
          RecordKind.gifts => sorted.where(
            (gift) =>
                switch (_giftFilter) {
                  _GiftFilter.all => true,
                  _GiftFilter.toGet => isGiftOutstanding(gift),
                  _GiftFilter.bought => !isGiftOutstanding(gift),
                } &&
                (query.isEmpty ||
                    [
                      gift.fields['title'],
                      _giftRecipientName(gift, list.people),
                      gift.fields['occasion'],
                    ].nonNulls.any(
                      (value) => value.toLowerCase().contains(query),
                    )),
          ),
          _ => sorted,
        };
        final content = Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 100),
              children: [
                if (detailId == null) ...[
                  SectionBanner(
                    title: giftScope == null
                        ? widget.title
                        : 'Gifts for ${recipientName ?? giftScope.fields['title']}',
                    subtitle: giftScope != null
                        ? ''
                        : widget.kind == RecordKind.renewals &&
                              sorted.isNotEmpty
                        ? switch (upcoming.length) {
                            0 => 'Nothing due in the next 60 days',
                            1 => '1 due in the next 60 days',
                            final count => '$count due in the next 60 days',
                          }
                        : widget.kind == RecordKind.people && sorted.isNotEmpty
                        ? '${sorted.length} ${sorted.length == 1 ? 'person' : 'people'} you celebrate'
                        : _introduction,
                    actions: [
                      if (widget.kind == RecordKind.occasions &&
                          list.occasions.isNotEmpty)
                        _occasionFilterButton(),
                      if (widget.kind == RecordKind.gifts && sorted.isNotEmpty)
                        _giftFilterButton(),
                      if (widget.kind == RecordKind.occasions)
                        CircleIconButton(
                          icon: Icons.settings_outlined,
                          tooltip: 'Occasion settings: reminders',
                          onPressed: _saving ? null : _openOccasionSettings,
                        ),
                      if (widget.kind == RecordKind.renewals)
                        ListMenuButton(
                          label: listOptionsLabel(AppList.lifeAdmin),
                          narrowed: _renewalFilter != _RenewalFilter.all,
                          onPressed: _saving
                              ? null
                              : () => _openLifeAdminOptions(
                                  visible,
                                  any: sorted.isNotEmpty,
                                  upcoming: upcoming.length,
                                  overdue: overdue.length,
                                ),
                        ),
                      if (widget.kind == RecordKind.people &&
                          giftScope == null) ...[
                        CircleIconButton(
                          icon: Icons.card_giftcard_rounded,
                          tooltip: 'All gift ideas',
                          onPressed: _saving ? null : _openAllGiftIdeas,
                        ),
                        CircleIconButton(
                          icon: Icons.settings_outlined,
                          tooltip:
                              'Birthday settings: reminders, ages, checklist',
                          onPressed: _saving ? null : _openBirthdaySettings,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (widget.kind == RecordKind.renewals &&
                      sorted.isNotEmpty) ...[
                    _lifeAdminSummary(sorted, upcoming, overdue),
                    const SizedBox(height: 12),
                  ],
                ],
                if (giftScope != null && recipient == null)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('This person has been removed.'),
                  ),
                if (widget.kind == RecordKind.gifts && sorted.isNotEmpty) ...[
                  _giftSearchField(),
                  const SizedBox(height: 12),
                ],
                if (widget.kind == RecordKind.occasions)
                  ..._occasionRows(context, list.occasions),
                if (sorted.isEmpty && widget.kind != RecordKind.occasions)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      detailId == null
                          ? giftScope == null
                                ? 'Add your first $_singular to get started.'
                                : 'No gift ideas saved for this person yet.'
                          : renewalId == null
                          ? 'This person has been removed.'
                          : 'This renewal has been removed.',
                    ),
                  ),
                if (detailId == null &&
                    sorted.isEmpty &&
                    widget.kind == RecordKind.renewals)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final template in _templates)
                        ActionChip(
                          avatar: LifeAdminArtwork(title: template, size: 26),
                          label: Text(template),
                          onPressed: _saving
                              ? null
                              : () => _edit(null, template),
                        ),
                    ],
                  ),
                if (sorted.isNotEmpty && visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      widget.kind == RecordKind.gifts
                          ? 'No gifts match.'
                          : 'No renewals in this view.',
                    ),
                  ),
                for (final (index, record) in visible.indexed) ...[
                  if (widget.kind == RecordKind.people &&
                      detailId == null &&
                      giftScope == null)
                    if (_monthLabel(
                          record,
                          index == 0 ? null : visible.elementAt(index - 1),
                        )
                        case final label?)
                      SettingsLabel(label),
                  if (renewalId != null)
                    _renewalDetail(context, record)
                  else
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: widget.kind == RecordKind.renewals
                          ? _renewalRow(context, record)
                          : _personOrGiftCard(
                              context,
                              record,
                              recipientName: widget.kind == RecordKind.gifts
                                  ? _giftRecipientName(record, list.people)
                                  : null,
                            ),
                    ),
                ],
                if (widget.kind == RecordKind.people &&
                    detailId == null &&
                    list.occasions.isNotEmpty) ...[
                  const SettingsLabel('Saved as occasions'),
                  for (final entry in list.occasions)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: _occasionRow(context, entry),
                    ),
                ],
              ],
            ),
          ),
        );
        return ColoredBox(
          color: paper,
          child: SizedBox.expand(
            child: SafeArea(
              top: !widget.showAppBar,
              bottom: false,
              left: false,
              right: false,
              child: content,
            ),
          ),
        );
      },
    ),
  );
}

enum _RenewalFilter { all, upcoming, overdue }

enum _GiftFilter { all, toGet, bought }

enum _OccasionFilter {
  all('All', 'Add an occasion to get started.'),
  holidays('Holidays', 'No holidays added yet.'),
  anniversaries('Anniversaries', 'No anniversaries added yet.'),
  milestones(
    'Milestones',
    'No milestones yet. Add one from someone’s page in People.',
  ),
  other('Other', 'No other occasions added yet.');

  const _OccasionFilter(this.label, this.emptyMessage);

  final String label;
  final String emptyMessage;

  bool includes(OccasionArt art) => switch (this) {
    all => true,
    anniversaries => art == OccasionArt.anniversary,
    milestones => art.isMilestoneArt,
    other => art == OccasionArt.custom,
    holidays => switch (art) {
      OccasionArt.birthday ||
      OccasionArt.anniversary ||
      OccasionArt.custom => false,
      _ => !art.isMilestoneArt,
    },
  };
}

/// What an editor returns when someone taps Delete.
const deleteRequest = <String, String>{'__delete': 'yes'};
