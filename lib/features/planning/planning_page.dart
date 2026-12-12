import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'gift_idea_flow.dart';
import 'life_admin_artwork.dart';
import 'life_admin_settings_page.dart';
import 'life_admin_steps.dart';
import 'occasion_settings_page.dart';
import 'notification_settings_page.dart';
import 'reminder_rules.dart';
import 'occasion_art.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../app/quick_add.dart';
import '../../app/list_filter_button.dart';
import '../../data/occasion_calendar.dart';
import '../../data/shopping_database.dart';
import 'occasion_plan_page.dart';
import 'occasion_history_page.dart' show giftsByPerson;
import 'birthday_dates.dart';
import '../../app/ry_icons.dart';
import '../people/people_page.dart' show PersonPage;
import 'birthday_settings_page.dart';

export '../../data/occasion_calendar.dart' show dateValue;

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
      uri.userInfo.isNotEmpty)
    return null;
  return uri;
}

DateTime advanceDate(DateTime due, String recurrence, {int periods = 1}) {
  final preset = OccasionPreset.calendarRules[recurrence];
  if (preset != null) return preset.inYear(due.year + periods);
  final months = switch (recurrence) {
    'Yearly' => 12,
    'Every six months' => 6,
    'Quarterly' => 3,
    'Monthly' => 1,
    _ => throw ArgumentError.value(recurrence, 'recurrence'),
  };
  final nextMonth = DateTime(due.year, due.month + months * periods);
  final lastDay = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
  return DateTime(
    nextMonth.year,
    nextMonth.month,
    due.day > lastDay ? lastDay : due.day,
  );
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

  final ShoppingDatabase database;
  final RecordKind kind;
  final String title;
  final IconData icon;
  final Color tint;
  final Future<void> Function()? onRecordsChanged;
  final ShoppingDatabase? reminderPreferences;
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
  late var _records = _loadList();
  bool _saving = false;
  _RenewalFilter _renewalFilter = _RenewalFilter.all;
  _OccasionFilter _occasionFilter = _OccasionFilter.all;
  _GiftFilter _giftFilter = _GiftFilter.all;
  bool _showAges = true;
  bool _showCosts = true;
  Map<int, List<OccasionTask>> _steps = {};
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

  Future<List<_OccasionEntry>> _loadOccasions() async {
    final [occasions, people, gifts] = await Future.wait([
      widget.database.loadRecords(RecordKind.occasions),
      widget.database.loadRecords(RecordKind.people),
      widget.database.loadRecords(RecordKind.gifts),
    ]);
    final giftsByOccasion = <int, List<HouseholdRecord>>{};
    final giftsByPerson = <int, List<HouseholdRecord>>{};
    for (final gift in gifts) {
      if (int.tryParse(gift.fields['occasionId'] ?? '') case final int id) {
        (giftsByOccasion[id] ??= []).add(gift);
      }
      if (int.tryParse(gift.fields['personId'] ?? '') case final int id) {
        (giftsByPerson[id] ??= []).add(gift);
      }
    }

    OccasionProgress progressFor(
      List<OccasionTask> tasks,
      Iterable<HouseholdRecord> linkedGifts,
    ) {
      final currentGifts = linkedGifts.toList();
      return occasionProgress(
        tasks,
        gifts: currentGifts.length,
        bought: currentGifts.where((gift) => !isGiftOutstanding(gift)).length,
      );
    }

    final today = DateUtils.dateOnly(DateTime.now());
    final entries = [
      for (final record in occasions)
        (
          record: record,
          date: DateTime.tryParse(record.fields['date'] ?? ''),
          art: OccasionArt.forRecord(record.fields),
          progress: progressFor(
            readOccasionTasks(record.fields['tasks']),
            (giftsByOccasion[record.id] ?? const []).where(
              (gift) => isCurrentOccasionGift(gift, record),
            ),
          ),
          personBirthday: false,
        ),
      for (final person in people)
        if (birthdayPlanDate(person, today) case final DateTime date)
          (
            record: person,
            date: date,
            art: OccasionArt.birthday,
            progress: progressFor(
              readBirthdayTasks(person, date.year),
              (giftsByPerson[person.id] ?? const []).where(
                (gift) => plannedBirthdayGiftYear(gift, person.id) == date.year,
              ),
            ),
            personBirthday: true,
          ),
    ];
    final earliest = DateTime(0);
    entries.sort((left, right) {
      final byDone = (left.record.fields['complete'] ?? '').compareTo(
        right.record.fields['complete'] ?? '',
      );
      if (byDone != 0) return byDone;
      return (left.date ?? earliest).compareTo(right.date ?? earliest);
    });
    return entries;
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
    RecordKind.settings ||
    RecordKind.recommendations ||
    RecordKind.tasks ||
    RecordKind.catchUp ||
    RecordKind.wishes => throw StateError('This kind does not use the planner'),
  };

  String get _introduction => switch (widget.kind) {
    RecordKind.people => 'Everyone you celebrate, with their gift ideas.',
    RecordKind.occasions =>
      'Give yourself time to plan for the dates that matter.',
    RecordKind.gifts => 'Keep ideas, budgets and surprises in one place.',
    RecordKind.renewals =>
      'See what is due and keep a record of past renewals.',
    RecordKind.settings ||
    RecordKind.recommendations ||
    RecordKind.tasks ||
    RecordKind.catchUp ||
    RecordKind.wishes => throw StateError('This kind does not use the planner'),
  };

  SectionArtwork get _sectionArt => switch (widget.kind) {
    RecordKind.people => SectionArtwork.people,
    RecordKind.occasions => SectionArtwork.occasions,
    RecordKind.gifts => SectionArtwork.gifts,
    RecordKind.renewals => SectionArtwork.lifeAdmin,
    RecordKind.settings ||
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
      RecordKind.settings ||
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
    } catch (_) {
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
                  if (template != null) 'title': template,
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

  Future<void> _pickOccasion() async {
    final template = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  'Add an occasion',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              Expanded(
                child: ListView(
                  key: const ValueKey('occasion-presets'),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.add_circle_outline),
                      title: const Text('Custom occasion'),
                      onTap: () => Navigator.pop(context, ''),
                    ),
                    for (final title in _templates)
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: OccasionArtwork(
                            art: OccasionArt.forTitle(title),
                            size: 44,
                          ),
                          title: Text(title),
                          subtitle: Text(
                            OccasionPreset.values
                                    .where((preset) => preset.title == title)
                                    .firstOrNull
                                    ?.description ??
                                'Choose a date',
                          ),
                          onTap: () => Navigator.pop(context, title),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && template != null) {
      await _edit(null, template.isEmpty ? null : template);
    }
  }

  Future<Map<String, String>?> _showEditor(
    String title,
    List<Field> fields,
    Map<String, String> values, {
    Future<List<int>> Function(Map<String, String>)? schedule,
    bool canDelete = false,
  }) async {
    final kinds = fields.map((field) => field.relation).nonNulls.toSet();
    final linked = <RecordKind, List<HouseholdRecord>>{};
    try {
      for (final kind in kinds) {
        linked[kind] = await widget.database.loadRecords(kind);
      }
    } catch (_) {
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
        household: widget.database.sharedShopping,
        schedule: schedule,
        canDelete: canDelete,
      ),
    );
  }

  Future<Map<String, String>?> _showGiftIdea({
    HouseholdRecord? recipient,
    String? occasionLabel,
  }) async {
    final List<HouseholdRecord> people;
    final List<HouseholdRecord> occasions;
    try {
      people = recipient == null
          ? await widget.database.loadRecords(RecordKind.people)
          : const [];
      occasions = occasionLabel == null
          ? await widget.database.loadRecords(RecordKind.occasions)
          : const [];
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load gift choices. Try again.'),
          ),
        );
      }
      return null;
    }
    if (!mounted) return null;
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<Map<String, String>>(
        fullscreenDialog: true,
        builder: (_) => GiftIdeaFlow(
          people: people,
          occasions: occasions,
          household: widget.database.sharedShopping,
          recipient: recipient,
          occasionLabel: occasionLabel,
        ),
      ),
    );
  }

  Future<void> _complete(HouseholdRecord record) async {
    final fields = record.fields;
    final due = DateTime.parse(fields['date']!);
    final recurrence = fields['recurrence']!;
    final repeats = recurrence != 'One-off';
    final isRenewal = widget.kind == RecordKind.renewals;
    final today = DateUtils.dateOnly(DateTime.now());
    final nextAfter = isRenewal && due.isBefore(today) ? today : due;
    var next = '';
    if (repeats && recurrence != 'Custom') {
      var nextDue = advanceDate(due, recurrence);
      for (var periods = 2; isRenewal && !nextDue.isAfter(today); periods++) {
        nextDue = advanceDate(due, recurrence, periods: periods);
      }
      next = dateValue(nextDue);
    }
    final values = await _showEditor(
      isRenewal
          ? (repeats ? 'Record renewal' : 'Complete reminder')
          : 'Complete occasion',
      [
        if (repeats)
          field(
            'date',
            'Next due date',
            date: true,
            required: true,
            after: nextAfter,
          ),
        if (isRenewal)
          for (final (key, label) in _renewalTerms) field(key, label),
      ],
      {...fields, 'date': next},
    );
    if (values == null || !mounted) return;
    final history = isRenewal ? _history(fields) : null;
    if (history != null) {
      final previous = _renewalSnapshot(fields);
      final current = _renewalSnapshot(values);
      final last = history.firstOrNull;
      final priorPolicyRecorded =
          last != null &&
          (last['nextDue'] ?? last['due']) == fields['date'] &&
          _renewalTerms.every(
            (term) => (last[term.$1] ?? '') == (previous[term.$1] ?? ''),
          );
      if (!priorPolicyRecorded &&
          previous.isNotEmpty &&
          _renewalTerms.any((term) => previous[term.$1] != current[term.$1])) {
        history.insert(0, {
          'date': 'Previous policy',
          'due': fields['date'],
          ...previous,
        });
      }
      history.insert(0, {
        'date': dateValue(today),
        'due': fields['date'],
        if (repeats) 'nextDue': values['date'],
        ...current,
      });
    }
    await _change(
      () => widget.database.saveRecord(
        widget.kind,
        {
          ...values,
          'date': repeats ? values['date']! : fields['date']!,
          'complete': repeats ? '' : 'yes',
          if (widget.kind == RecordKind.occasions && repeats) ...{
            'occasionOccurrence': (occasionOccurrence(fields) + 1).toString(),
            // Keep this year's checklist for History.
            'planHistory':
                writePlanHistory(readPlanHistory(fields['planHistory']), (
                  order: occasionOccurrence(fields),
                  date: fields['date']!,
                  tasks: readOccasionTasks(fields['tasks']),
                )),
          },
          if (history != null) 'history': jsonEncode(history),
          if (repeats)
            'tasks': writeOccasionTasks(
              (isRenewal
                      ? _steps[record.id] ?? readOccasionTasks(fields['tasks'])
                      : readOccasionTasks(fields['tasks']))
                  .map((task) => (title: task.title, done: false)),
            ),
        },
        id: record.id,
        expected: record.fields,
      ),
    );
  }

  List<Map<String, dynamic>> _history(Map<String, String> fields) => [
    for (final entry in jsonDecode(fields['history'] ?? '[]') as List)
      Map<String, dynamic>.from(entry as Map),
  ];

  Widget _policyTerms(String? provider, String? cost, {required bool current}) {
    final terms = [
      if (provider != null && provider.isNotEmpty)
        (current ? 'Current provider' : 'Provider', provider, ink),
      if (cost != null && cost.isNotEmpty) ('Amount paid', cost, pine),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < terms.length; index++) ...[
          if (index > 0) const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(terms[index].$1, style: TextStyle(color: plum)),
                const SizedBox(height: 3),
                Text(
                  terms[index].$2,
                  style: TextStyle(
                    color: terms[index].$3,
                    fontWeight: FontWeight.w800,
                    fontSize: current ? 20 : 16,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _renewalHistory(
    BuildContext context,
    List<Map<String, dynamic>> entries,
  ) {
    final dates = MaterialLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        Text('Renewal history', style: pageHeading.copyWith(fontSize: 22)),
        const SizedBox(height: 8),
        for (final entry in entries)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.history_rounded, size: 18, color: plum),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          switch (DateTime.tryParse(
                            entry['date']?.toString() ?? '',
                          )) {
                            final DateTime date =>
                              'Recorded ${dates.formatShortDate(date)}',
                            null =>
                              entry['date']?.toString() ?? 'Earlier renewal',
                          },
                          style: TextStyle(
                            color: plum,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if ((entry['provider']?.toString() ?? '').isNotEmpty ||
                      (entry['cost']?.toString() ?? '').isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _policyTerms(
                      entry['provider']?.toString(),
                      entry['cost']?.toString(),
                      current: false,
                    ),
                    const SizedBox(height: 5),
                  ],
                  if (DateTime.tryParse(entry['due']?.toString() ?? '')
                      case final DateTime due)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        '${entry.containsKey('nextDue') ? 'Was due' : 'Due'} ${dates.formatShortDate(due)}',
                      ),
                    ),
                  if (DateTime.tryParse(entry['nextDue']?.toString() ?? '')
                      case final DateTime nextDue)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text('Next due ${dates.formatShortDate(nextDue)}'),
                    ),
                  if (entry['reference'] case final String reference
                      when reference.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text('Reference: $reference'),
                    ),
                  if (entry['notes'] case final String notes
                      when notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(notes),
                    ),
                  if (entry['link'] case final String link when link.isNotEmpty)
                    _recordDetail(field('link', 'Link'), link),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _openOccasion(_OccasionEntry entry) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => entry.personBirthday
            ? _birthdayPlan(entry.record.id)
            : _occasionPlan(entry.record.id),
      ),
    );
    if (mounted) {
      setState(() {
        _records = _loadList();
      });
    }
  }

  Future<void> _openGiftIdeas(HouseholdRecord person) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PlanningPage(
            database: widget.database,
            kind: RecordKind.gifts,
            title: 'Gift ideas',
            icon: Icons.card_giftcard_rounded,
            tint: washFor(const Color(0xffeae2f5)),
            giftRecipient: person,
          ),
        ),
      );

  Future<void> _openRenewal(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlanningPage(
          database: widget.database,
          kind: widget.kind,
          title: widget.title,
          icon: widget.icon,
          tint: widget.tint,
          openRenewalId: id,
          onRecordsChanged: widget.onRecordsChanged,
          reminderPreferences: widget.reminderPreferences,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _records = _loadList();
      });
    }
  }

  Widget _renewalFilters(int upcoming, int overdue) => ListFilterButton(
    value: _renewalFilter,
    options: {
      _RenewalFilter.all: 'All',
      _RenewalFilter.upcoming: 'Due soon ($upcoming)',
      _RenewalFilter.overdue: 'Overdue ($overdue)',
    },
    onChanged: (filter) => setState(() => _renewalFilter = filter),
  );

  Widget _giftFilterButton() => ListFilterButton(
    value: _giftFilter,
    options: const {
      _GiftFilter.all: 'All gifts',
      _GiftFilter.toGet: 'Still to get',
      _GiftFilter.bought: 'Bought',
    },
    onChanged: (filter) => setState(() => _giftFilter = filter),
  );

  Widget _occasionFilterButton() => ListFilterButton(
    value: _occasionFilter,
    options: {
      for (final filter in _OccasionFilter.values) filter: filter.label,
    },
    onChanged: (filter) => setState(() => _occasionFilter = filter),
  );

  List<Widget> _occasionRows(
    BuildContext context,
    List<_OccasionEntry> entries,
  ) {
    final visible = entries.where(
      (entry) => _occasionFilter.includes(entry.art),
    );
    return [
      if (visible.isEmpty)
        Padding(
          padding: const EdgeInsets.all(18),
          child: Text(_occasionFilter.emptyMessage),
        ),
      for (final entry in visible)
        Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: _occasionRow(context, entry),
        ),
    ];
  }

  Widget _lifeAdminSummary(
    List<HouseholdRecord> all,
    List<HouseholdRecord> upcoming,
    List<HouseholdRecord> overdue,
  ) {
    final year = DateTime.now().year;
    var total = 0.0;
    for (final record in all) {
      final date = DateTime.tryParse(record.fields['date'] ?? '');
      final cost = parseCost(record.fields['cost']);
      if (cost == null || date == null || date.year != year) continue;
      total += cost;
    }
    Widget card(String label, String value, {Color? colour}) => Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: porcelain,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: rule),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SettingsLabel(label),
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: colour ?? ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        if (_showCosts) ...[
          card(
            'This year',
            '£${total.toStringAsFixed(total % 1 == 0 ? 0 : 2)}',
          ),
          const SizedBox(width: 10),
        ],
        card('Due soon', '${upcoming.length}'),
        if (overdue.isNotEmpty) ...[
          const SizedBox(width: 10),
          card('Overdue', '${overdue.length}', colour: coral),
        ],
      ],
    );
  }

  Widget _renewalRow(BuildContext context, HouseholdRecord record) {
    final values = record.fields;
    final date = DateTime.tryParse(values['date'] ?? '');
    final completed = values['complete'] == 'yes';
    final overdue =
        !completed &&
        date != null &&
        date.isBefore(DateUtils.dateOnly(DateTime.now()));
    final due = date == null
        ? null
        : MaterialLocalizations.of(context).formatMediumDate(date);
    final provider = values['provider'];
    final cost = _showCosts ? values['cost'] : null;
    final steps = _steps[record.id] ?? const <OccasionTask>[];
    final plan = completed ? null : lifeAdminStepPlan(steps, values);
    final nextStep = plan?.now;
    final doneSteps = steps.where((step) => step.done).length;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      leading: completed || overdue
          ? CircleAvatar(
              backgroundColor: overdue
                  ? washFor(const Color(0xffffe3e6))
                  : washFor(const Color(0xffefe2f5)),
              foregroundColor: overdue ? coral : plum,
              child: Icon(
                completed ? Icons.check_rounded : Icons.event_repeat_rounded,
              ),
            )
          : LifeAdminArtwork(title: values['title']!),
      title: Text(
        values['title']!,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (completed ||
              overdue ||
              due != null ||
              (provider != null && provider.isNotEmpty))
            Text(
              [
                if (completed) 'Completed' else if (overdue) 'Overdue',
                ?due,
                if (provider != null && provider.isNotEmpty) provider,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: overdue
                  ? TextStyle(color: coral, fontWeight: FontWeight.w600)
                  : null,
            ),
          if (nextStep != null) ...[
            Text(
              'Next: $nextStep',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: accent, fontWeight: FontWeight.w600),
            ),
            Text('$doneSteps of ${steps.length} steps done'),
          ] else if (plan?.upcoming != null)
            Text(
              'Nothing to do for now',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: pine, fontWeight: FontWeight.w600),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cost != null && cost.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 82),
              child: Text(
                cost,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(color: pine, fontWeight: FontWeight.w800),
              ),
            ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
      onTap: () => _openRenewal(record.id),
    );
  }

  Widget _renewalDetail(BuildContext context, HouseholdRecord record) {
    final values = record.fields;
    final date = DateTime.tryParse(values['date'] ?? '');
    final recurrence = switch (values['recurrence']) {
      'Yearly' => 'Renews annually',
      'Monthly' => 'Renews monthly',
      'Quarterly' => 'Renews quarterly',
      'Every six months' => 'Renews every six months',
      'Custom' => 'Custom schedule',
      _ => 'One-off reminder',
    };
    final complete = values['complete'] == 'yes';
    final fields = [
      (
        'Renewal date',
        date == null
            ? null
            : MaterialLocalizations.of(context).formatFullDate(date),
      ),
      ('Reminder', values['lead']),
      for (final field in _fields.where(
        (field) => const {
          'reference',
          'person',
          'visibility',
          'notes',
        }.contains(field.key),
      ))
        (field.label, values[field.key]),
    ];
    final history = _history(values);
    final steps = _steps[record.id] ?? const <OccasionTask>[];
    final plan = complete ? null : lifeAdminStepPlan(steps, values);
    final next = plan?.now;
    final dates = MaterialLocalizations.of(context);
    final daysLeft = date
        ?.difference(DateUtils.dateOnly(DateTime.now()))
        .inDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionBanner(
          title: values['title']!,
          subtitle: complete ? '$recurrence · Completed' : recurrence,
          art: SectionArtwork.lifeAdmin,
        ),
        if (next != null) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('renewal-do-now'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: washFor(const Color(0xfffde6d8)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text.rich(
              TextSpan(
                style: TextStyle(
                  color: inkFor(const Color(0xff7c2d12)),
                  height: 1.4,
                ),
                children: [
                  const TextSpan(
                    text: 'What to do now: ',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(
                    text: daysLeft == null
                        ? next
                        : daysLeft < 0
                        ? '$next. This is overdue.'
                        : '$next. ${daysLeft == 0 ? 'It renews today' : '$daysLeft ${daysLeft == 1 ? 'day' : 'days'} to go'}.',
                  ),
                ],
              ),
            ),
          ),
        ] else if (plan?.upcoming case final upcoming?) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('renewal-nothing-yet'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AreaColour.lists.background,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: AreaColour.lists.foreground,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(color: ink, height: 1.4),
                      children: [
                        TextSpan(
                          text: 'Nothing to do for now. ',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AreaColour.lists.foreground,
                          ),
                        ),
                        TextSpan(
                          text:
                              '$upcoming from ${dates.formatMediumDate(plan!.startsOn!)}.',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SettingsLabel('Before it renews'),
        SettingsGroup(
          children: [
            for (final (index, step) in steps.indexed)
              CheckboxListTile(
                controlAffinity: ListTileControlAffinity.leading,
                value: step.done,
                title: Text(
                  step.title,
                  style: step.done
                      ? TextStyle(
                          color: muted,
                          decoration: TextDecoration.lineThrough,
                        )
                      : null,
                ),
                subtitle: step.done
                    ? null
                    : Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: InkWell(
                          key: ValueKey('step-lead-$index'),
                          borderRadius: BorderRadius.circular(8),
                          onTap: _saving
                              ? null
                              : () => _chooseLead(record, step.title),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 15,
                                  color: accent,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  stepLeadLabel(
                                    stepLeadDays(values, step.title),
                                  ),
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                onChanged: _saving
                    ? null
                    : (done) => _saveSteps(record, [
                        for (final (other, item) in steps.indexed)
                          other == index
                              ? (title: item.title, done: done == true)
                              : item,
                      ]),
              ),
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: const Text('Add a step'),
              onTap: _saving ? null : () => _addStep(record, steps),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            'These steps come back every time it renews. Change the usual steps in Life Admin settings.',
            style: TextStyle(fontSize: 13, color: muted),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if ((values['provider'] ?? '').isNotEmpty ||
                  (values['cost'] ?? '').isNotEmpty)
                ColoredBox(
                  color: washFor(const Color(0xfff6edf8)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _policyTerms(
                      values['provider'],
                      values['cost'],
                      current: true,
                    ),
                  ),
                ),
              for (final (label, value) in fields)
                if (value != null && value.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(label, style: TextStyle(color: plum)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            value,
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
              if (values['link'] case final String link when link.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: _recordDetail(field('link', 'Link'), link),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (!complete)
          FilledButton.icon(
            onPressed: _saving ? null : () => _complete(record),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(Icons.check_rounded),
            label: Text(
              values['recurrence'] == 'One-off'
                  ? 'Mark complete'
                  : 'Mark as renewed',
            ),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            TextButton(
              onPressed: _saving ? null : () => _edit(record),
              child: const Text('Edit'),
            ),
            TextButton(
              onPressed: _saving ? null : () => _delete(record),
              child: const Text('Delete'),
            ),
          ],
        ),
        if (history.isNotEmpty) _renewalHistory(context, history),
      ],
    );
  }

  Future<void> _saveSteps(HouseholdRecord record, List<OccasionTask> steps) =>
      _change(
        () => widget.database.saveRecord(
          RecordKind.renewals,
          {...record.fields, 'tasks': writeOccasionTasks(steps)},
          id: record.id,
          expected: record.fields,
        ),
      );

  /// Lets someone choose how long before the renewal a step needs doing.
  Future<void> _chooseLead(HouseholdRecord record, String step) async {
    final current = stepLeadDays(record.fields, step);
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                'When should “$step” start?',
                style: pageHeading.copyWith(fontSize: 20),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Until then the renewal says there’s nothing to do.',
                style: TextStyle(color: muted, fontSize: 13.5),
              ),
            ),
            for (final days in {...stepLeadChoices, current}.toList()..sort())
              RadioListTile<int>(
                value: days,
                groupValue: current,
                title: Text(stepLeadLabel(days)),
                onChanged: (value) => Navigator.pop(context, value),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || picked == current || !mounted) return;
    final leads = readStepLeads(record.fields['stepLeads'])..[step] = picked;
    await _change(
      () => widget.database.saveRecord(
        RecordKind.renewals,
        {...record.fields, 'stepLeads': jsonEncode(leads)},
        id: record.id,
        expected: record.fields,
      ),
    );
  }

  Future<void> _addStep(
    HouseholdRecord record,
    List<OccasionTask> steps,
  ) async {
    final controller = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add a step'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Step'),
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (title == null || title.trim().isEmpty || !mounted) return;
    await _saveSteps(record, [...steps, (title: title.trim(), done: false)]);
  }

  Future<void> _openLifeAdminSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => LifeAdminSettingsPage(
          database: widget.database,
          reminderPreferences: widget.reminderPreferences ?? widget.database,
          onChanged: widget.onRecordsChanged,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _records = _loadList();
      });
    }
  }

  Widget _occasionPlan(int id) => OccasionPlanPage(
    database: widget.database,
    occasionId: id,
    onRecordsChanged: widget.onRecordsChanged,
    onEdit: _edit,
    onComplete: _complete,
    onDelete: _delete,
    onAddGift: (occasion, _) => _addGiftToOccasion(occasion),
    onEditGift: _editGift,
  );

  Widget _birthdayPlan(int id) => OccasionPlanPage.birthday(
    database: widget.database,
    personId: id,
    onRecordsChanged: widget.onRecordsChanged,
    onOpenPerson: (person) => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PersonPage(
          database: widget.database,
          personId: person.id,
          reminderPreferences: widget.reminderPreferences,
          onRecordsChanged: widget.onRecordsChanged,
        ),
      ),
    ),
    onAddGift: (person, date) => _addGiftToBirthday(person, date!),
    onEditGift: _editGift,
  );

  /// Edits a gift from an occasion or birthday plan, keeping its link.
  Future<void> _editGift(HouseholdRecord gift) async {
    final values = await _showEditor(
      'Edit gift idea',
      _fieldsFor(
        RecordKind.gifts,
      ).where((field) => field.key != 'occasion').toList(),
      gift.fields,
      canDelete: true,
    );
    if (values == null || !mounted) return;
    if (values['__delete'] == 'yes') {
      await widget.database.deleteRecord(
        RecordKind.gifts,
        gift.id,
        expected: gift.fields,
      );
      return;
    }
    final updated = {...gift.fields, ...values};
    if (int.tryParse(updated['personId'] ?? '') case final int id
        when updated['personId'] != gift.fields['personId']) {
      final person = (await widget.database.loadRecords(
        RecordKind.people,
      )).where((record) => record.id == id).firstOrNull;
      if (person == null) throw const StaleRecordException();
      updated['person'] = person.fields['title']!;
    }
    await widget.database.saveRecord(
      RecordKind.gifts,
      updated,
      id: gift.id,
      expected: gift.fields,
    );
  }

  /// Gift ideas not yet planned for any occasion or birthday, for [person]
  /// or for everyone.
  Future<List<HouseholdRecord>> _looseIdeas({HouseholdRecord? person}) async =>
      (await widget.database.loadRecords(RecordKind.gifts))
          .where(
            (gift) =>
                isGiftOutstanding(gift) &&
                (gift.fields['occasionId'] ?? '').isEmpty &&
                (gift.fields['birthdayGiftYear'] ?? '').isEmpty &&
                (person == null || gift.fields['personId'] == '${person.id}'),
          )
          .toList();

  /// Offers saved ideas before a new one. Returns the idea picked, or null
  /// with [newIdea] true for a new one. Both null means the sheet closed.
  Future<({HouseholdRecord? idea, bool newIdea})> _pickIdea(
    List<HouseholdRecord> ideas, {
    String? name,
  }) async {
    if (ideas.isEmpty) return (idea: null, newIdea: true);
    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: paper,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                name == null ? 'Use a saved idea?' : 'Ideas for $name',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Pick one you’ve already saved, or add a new idea.',
                style: TextStyle(color: muted),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final MapEntry(key: person, value: group)
                          in giftsByPerson(ideas).entries) ...[
                        if (name == null) SettingsLabel(person),
                        SettingsGroup(
                          children: [
                            for (final idea in group)
                              ListTile(
                                leading: const RyIconTile(
                                  'section-gifts',
                                  size: 32,
                                ),
                                title: Text(idea.fields['title'] ?? ''),
                                subtitle: (idea.fields['cost'] ?? '').isEmpty
                                    ? null
                                    : Text(idea.fields['cost']!),
                                onTap: () => Navigator.pop(sheetContext, idea),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => Navigator.pop(sheetContext, 'new'),
                icon: const Icon(Icons.add_rounded),
                label: const Text('A new gift idea'),
              ),
            ],
          ),
        ),
      ),
    );
    return switch (picked) {
      final HouseholdRecord idea => (idea: idea, newIdea: false),
      'new' => (idea: null, newIdea: true),
      _ => (idea: null, newIdea: false),
    };
  }

  Future<void> _addGiftToBirthday(HouseholdRecord person, DateTime date) async {
    final choice = await _pickIdea(
      await _looseIdeas(person: person),
      name: person.fields['title'],
    );
    if (!mounted) return;
    if (choice.idea case final idea?) {
      await widget.database.saveRecord(
        RecordKind.gifts,
        {
          ...idea.fields,
          'occasion': 'Birthday',
          'occasionDate': dateValue(date),
          'birthdayGiftYear': '${date.year}',
        },
        id: idea.id,
        expected: idea.fields,
      );
      return;
    }
    if (!choice.newIdea) return;
    final gift = await _showGiftIdea(
      recipient: person,
      occasionLabel: 'Birthday',
    );
    if (gift == null || !mounted) return;
    await widget.database.transaction(() async {
      final current = (await widget.database.loadRecords(
        RecordKind.people,
      )).where((record) => record.id == person.id).firstOrNull;
      if (current == null ||
          birthdayPlanDate(current, DateTime.now()) != date) {
        throw const StaleRecordException();
      }
      await widget.database.saveRecord(RecordKind.gifts, {
        ...gift,
        'person': current.fields['title']!,
        'personId': '${current.id}',
        'occasion': 'Birthday',
        'occasionDate': dateValue(date),
        'birthdayGiftYear': '${date.year}',
      });
    });
  }

  Future<void> _addGiftToOccasion(HouseholdRecord occasion) async {
    final choice = await _pickIdea(await _looseIdeas());
    if (!mounted) return;
    if (choice.idea case final idea?) {
      await widget.database.saveRecord(
        RecordKind.gifts,
        {...idea.fields, ...giftOccasionFields(occasion)},
        id: idea.id,
        expected: idea.fields,
      );
      return;
    }
    if (!choice.newIdea) return;
    final gift = await _showGiftIdea(occasionLabel: occasion.fields['title']!);
    if (gift == null || !mounted) return;
    await widget.database.transaction(() async {
      final current = (await widget.database.loadRecords(
        RecordKind.occasions,
      )).where((record) => record.id == occasion.id).firstOrNull;
      if (current == null ||
          occasionOccurrence(current.fields) !=
              occasionOccurrence(occasion.fields)) {
        throw const StaleRecordException();
      }
      if (int.tryParse(gift['personId'] ?? '') case final int personId) {
        final people = await widget.database.loadRecords(RecordKind.people);
        final person = people.where((item) => item.id == personId).firstOrNull;
        if (person == null) throw const StaleRecordException();
        gift['person'] = person.fields['title']!;
      }
      await widget.database.saveRecord(RecordKind.gifts, {
        ...gift,
        ...giftOccasionFields(current),
      });
    });
  }

  Widget _occasionRow(BuildContext context, _OccasionEntry entry) {
    final record = entry.record;
    final progress = entry.progress;
    final left = progress.left;
    final total = progress.total;
    final art = entry.art;
    final showSummary = record.fields['complete'] != 'yes' && total > 0;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      leading: OccasionArtwork(art: art, size: 40),
      title: Text(
        entry.personBirthday
            ? "${record.fields['title']}'s birthday"
            : record.fields['title']!,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.personBirthday
                ? MaterialLocalizations.of(
                    context,
                  ).formatMediumDate(entry.date!)
                : _subtitle(context, record.fields),
          ),
          if (showSummary) ...[
            const SizedBox(height: 6),
            Text(
              left == 0 ? 'All caught up' : occasionRemainingLabel(left),
              style: TextStyle(color: pine, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 5),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: progress.completedFraction,
                minHeight: 4,
                borderRadius: BorderRadius.circular(4),
                color: pine,
              ),
            ),
          ],
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openOccasion(entry),
    );
  }

  Widget _personOrGiftCard(
    BuildContext context,
    HouseholdRecord record, {
    String? recipientName,
  }) {
    final values = {
      ...record.fields,
      if (recipientName != null) 'person': recipientName,
    };
    final title = values['title']!;
    final gift = widget.kind == RecordKind.gifts;
    final shared = values['visibility'] == 'Household';
    final subtitle = gift
        ? [
            if (widget.giftRecipient == null) values['person'],
            values['occasion'],
            values['status'],
            values['cost'],
          ].nonNulls.where((value) => value.isNotEmpty).join(' · ')
        : widget.kind == RecordKind.people
        ? _birthdayLine(values)
        : _subtitle(context, values);
    if (gift) {
      return ListTile(
        key: ValueKey('gift-${record.id}'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: const RyIconTile('section-gifts'),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(
          [
            if (subtitle.isNotEmpty) subtitle,
            shared ? 'Household' : 'Private surprise',
          ].join('\n'),
        ),
        trailing: const Icon(Icons.edit_outlined, size: 20),
        onTap: _saving ? null : () => _edit(record),
      );
    }
    // Tapping someone opens their birthday page, full screen like an
    // occasion. Its person button has their details, gift ideas and Edit.
    if (widget.kind == RecordKind.people &&
        widget.openPersonId == null &&
        birthdayPlanDate(record, DateTime.now()) != null) {
      return ListTile(
        key: ValueKey('birthday-${record.id}'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: washFor(const Color(0xffffdfe7)),
          foregroundColor: coral,
          child: Text(
            title.trim().characters.firstOrNull?.toUpperCase() ?? '•',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: subtitle.isEmpty ? null : Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _saving
            ? null
            : () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => _birthdayPlan(record.id)),
                );
                if (mounted) {
                  setState(() {
                    _records = _loadList();
                  });
                }
              },
      );
    }
    return ExpansionTile(
      key: PageStorageKey(record.id),
      initiallyExpanded: widget.openPersonId == record.id,
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      leading: CircleAvatar(
        backgroundColor: gift
            ? washFor(const Color(0xfff0e0f6))
            : washFor(const Color(0xffffdfe7)),
        foregroundColor: gift ? plum : coral,
        child: gift
            ? const Icon(Icons.card_giftcard_rounded, size: 20)
            : Text(
                title.trim().characters.firstOrNull?.toUpperCase() ?? '•',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: subtitle.isEmpty && !gift
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (subtitle.isNotEmpty) Text(subtitle),
                if (gift)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      children: [
                        Icon(
                          shared
                              ? Icons.group_outlined
                              : Icons.lock_outline_rounded,
                          size: 15,
                          color: plum,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            shared ? 'Household' : 'Private surprise',
                            style: TextStyle(
                              color: plum,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final field in _fields.skip(1))
          if (field.key != 'visibility' && (values[field.key] ?? '').isNotEmpty)
            _recordDetail(field, values[field.key]!),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!gift &&
                widget.openPersonId == null &&
                birthdayPlanDate(record, DateTime.now()) != null)
              FilledButton.tonalIcon(
                onPressed: _saving
                    ? null
                    : () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => _birthdayPlan(record.id),
                          ),
                        );
                        if (mounted)
                          setState(() {
                            _records = _loadList();
                          });
                      },
                icon: const Icon(Icons.cake_outlined, size: 18),
                label: const Text('Birthday plan'),
              ),
            if (!gift)
              FilledButton.tonalIcon(
                onPressed: _saving ? null : () => _openGiftIdeas(record),
                icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                label: const Text('Gift ideas'),
              ),
            OutlinedButton(
              onPressed: _saving ? null : () => _edit(record),
              child: const Text('Edit'),
            ),
            TextButton(
              onPressed: _saving ? null : () => _delete(record),
              child: const Text('Delete'),
            ),
          ],
        ),
      ],
    );
  }

  DateTime? _nextBirthday(HouseholdRecord person, DateTime now) {
    final birthday = DateTime.tryParse(person.fields['date'] ?? '');
    return birthday == null ? null : nextBirthday(birthday, now);
  }

  String? _monthLabel(HouseholdRecord record, HouseholdRecord? previous) {
    final now = DateTime.now();
    final next = _nextBirthday(record, now);
    final before = previous == null ? null : _nextBirthday(previous, now);
    if (next == null) {
      return previous == null || before != null ? 'No birthday saved' : null;
    }
    if (before != null &&
        before.year == next.year &&
        before.month == next.month) {
      return null;
    }
    final month = MaterialLocalizations.of(context).formatMonthYear(next);
    return next.year == now.year ? month.split(' ').first : month;
  }

  String _birthdayLine(Map<String, String> values) {
    final birthday = DateTime.tryParse(values['date'] ?? '');
    if (birthday == null) return values['relationship'] ?? '';
    final now = DateUtils.dateOnly(DateTime.now());
    final next = nextBirthday(birthday, now);
    final days = next.difference(now).inDays;
    final when = switch (days) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => MaterialLocalizations.of(context).formatShortMonthDay(next),
    };
    final age = next.year - birthday.year;
    return [
      when,
      if (_showAges && birthday.year > 1900 && age > 0) 'turns $age',
      if ((values['relationship'] ?? '').isNotEmpty) values['relationship']!,
    ].join(' · ');
  }

  Future<void> _openAllGiftIdeas() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlanningPage(
          database: widget.database,
          kind: RecordKind.gifts,
          title: 'All gift ideas',
          icon: Icons.card_giftcard_rounded,
          tint: AreaColour.birthdays.background,
          onRecordsChanged: widget.onRecordsChanged,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _records = _loadList();
      });
    }
  }

  Future<void> _openOccasionSettings() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => OccasionSettingsPage(
        reminderPreferences: widget.reminderPreferences ?? widget.database,
        onChanged: widget.onRecordsChanged,
      ),
    ),
  );

  Future<void> _openBirthdaySettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BirthdaySettingsPage(
          database: widget.database,
          reminderPreferences: widget.reminderPreferences ?? widget.database,
          onChanged: widget.onRecordsChanged,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _records = _loadList();
      });
    }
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
        title: Text('Delete $_singular?'),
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
        : dated && date != null && date.isBefore(now)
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

  String? _giftRecipientName(
    HouseholdRecord gift,
    Map<int, HouseholdRecord> people,
  ) =>
      people[int.tryParse(gift.fields['personId'] ?? '')]?.fields['title'] ??
      gift.fields['person'];

  Widget _giftSearchField() => TextField(
    controller: _giftSearch,
    textInputAction: TextInputAction.search,
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration(
      labelText: 'Search gifts',
      hintText: 'Gift, recipient or occasion',
      prefixIcon: const Icon(Icons.search_rounded),
      suffixIcon: _giftSearch.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear gift search',
              onPressed: () => setState(_giftSearch.clear),
              icon: const Icon(Icons.close_rounded),
            ),
    ),
  );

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
        if (list == null)
          return const Center(child: CircularProgressIndicator());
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
              if (widget.kind == RecordKind.renewals) {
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
                            0 => 'No renewals due in the next 60 days.',
                            1 => '1 renewal due in the next 60 days.',
                            final count =>
                              '$count renewals due in the next 60 days.',
                          }
                        : widget.kind == RecordKind.people && sorted.isNotEmpty
                        ? '${sorted.length} ${sorted.length == 1 ? 'person' : 'people'} you celebrate'
                        : _introduction,
                    art: _sectionArt,
                    actions: [
                      if (widget.kind == RecordKind.occasions &&
                          list.occasions.isNotEmpty)
                        _occasionFilterButton(),
                      if (widget.kind == RecordKind.renewals &&
                          sorted.isNotEmpty)
                        _renewalFilters(upcoming.length, overdue.length),
                      if (widget.kind == RecordKind.gifts && sorted.isNotEmpty)
                        _giftFilterButton(),
                      if (widget.kind == RecordKind.occasions)
                        CircleIconButton(
                          icon: Icons.settings_outlined,
                          tooltip: 'Occasion settings: reminders',
                          onPressed: _saving ? null : _openOccasionSettings,
                        ),
                      if (widget.kind == RecordKind.renewals)
                        CircleIconButton(
                          icon: Icons.settings_outlined,
                          tooltip:
                              'Life Admin settings: types, reminders, costs',
                          onPressed: _saving ? null : _openLifeAdminSettings,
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
        return DecoratedBox(
          decoration: BoxDecoration(gradient: blushWash),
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
  other('Other', 'No other occasions added yet.');

  const _OccasionFilter(this.label, this.emptyMessage);

  final String label;
  final String emptyMessage;

  bool includes(OccasionArt art) => switch (this) {
    all => true,
    anniversaries => art == OccasionArt.anniversary,
    other => art == OccasionArt.custom,
    holidays => switch (art) {
      OccasionArt.birthday ||
      OccasionArt.anniversary ||
      OccasionArt.custom => false,
      _ => true,
    },
  };
}

/// What an editor returns when someone taps Delete.
const deleteRequest = <String, String>{'__delete': 'yes'};

class _RecordEditor extends StatefulWidget {
  const _RecordEditor({
    required this.title,
    required this.fields,
    required this.initial,
    required this.linked,
    required this.household,
    this.schedule,
    this.canDelete = false,
  });

  /// Shows Delete, which closes the editor with [deleteRequest].
  final bool canDelete;
  final String title;
  final List<Field> fields;
  final Map<String, String> initial;
  final Map<RecordKind, List<HouseholdRecord>> linked;
  final bool household;
  final Future<List<int>> Function(Map<String, String>)? schedule;

  @override
  State<_RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<_RecordEditor> {
  final _form = GlobalKey<FormState>();
  late final _values = {...widget.initial};

  Future<void> _editReminderSchedule() async {
    final load = widget.schedule!;
    final initial = await load({
      ..._values,
      'title': _controllers['title']!.text,
    });
    if (!mounted) return;
    final selection = await showReminderStagesEditor(
      context,
      title: 'Reminder schedule',
      initial: initial,
      inheritLabel: 'Use global schedule',
    );
    if (selection != null && mounted) {
      setState(() => _values['reminderStages'] = selection);
    }
  }

  String get _scheduleSummary {
    final value = _values['reminderStages'];
    final stages = parseReminderStages(value);
    if (stages == null)
      return value == null && _values['lead'] != null
          ? 'Previous reminder · ${_values['lead']}'
          : 'Uses global schedule';
    if (stages.isEmpty) return 'Off';
    return stages
        .map((days) => days == 0 ? 'On the day' : '$days days before')
        .join(' · ');
  }

  String? _visibilityHint(Field field) {
    if (!widget.household || field.key != 'visibility') return null;
    if ((_values[field.key] ?? field.choices.first) == 'Household') {
      return 'Included in the next household sync.';
    }
    if (widget.initial['visibility'] == 'Household') {
      return 'Removed from the active household on the next sync. Earlier copies may remain in GitHub’s history.';
    }
    return 'Stays on this device.';
  }

  late final _controllers = {
    for (final field in widget.fields)
      if (field.choices.isEmpty && field.relation == null)
        field.key: TextEditingController(text: _values[field.key] ?? ''),
  };

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(
    TextEditingController controller,
    DateTime? after,
  ) async {
    final first = after == null
        ? DateTime(1900)
        : DateTime(after.year, after.month, after.day + 1);
    final current = DateTime.tryParse(controller.text) ?? DateTime.now();
    final last = DateTime(
      [2200, first.year + 1, current.year].reduce((a, b) => a > b ? a : b),
      12,
      31,
    );
    final chosen = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: current.isBefore(first) ? first : current,
    );
    if (chosen != null && mounted) controller.text = dateValue(chosen);
  }

  Widget _relationField(Field field) {
    final idKey = '${field.key}Id';
    final previous = _values[idKey] ?? '';
    final label = _values[field.key] ?? '';
    final options = {
      '': 'None',
      for (final record in widget.linked[field.relation]!)
        record.id.toString(): record.fields['title']!,
    };
    final selected = label.isNotEmpty && !options.containsKey(previous)
        ? 'previous'
        : previous.isEmpty && label.isNotEmpty
        ? 'previous'
        : previous;
    if (selected == 'previous') options[selected] = label;
    return DropdownButtonFormField<String>(
      initialValue: options.containsKey(selected) ? selected : '',
      isExpanded: true,
      decoration: InputDecoration(labelText: field.label),
      items: [
        for (final option in options.entries)
          DropdownMenuItem(value: option.key, child: Text(option.value)),
      ],
      onChanged: (value) {
        if (value == null || value == 'previous') return;
        _values[idKey] = value;
        _values[field.key] = value.isEmpty ? '' : options[value]!;
      },
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: SizedBox(
      width: 400,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.fields.isEmpty)
              const Text('Mark this one-off occasion complete?'),
            for (final field in widget.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: field.relation != null
                    ? _relationField(field)
                    : field.choices.isNotEmpty
                    ? DropdownButtonFormField<String>(
                        initialValue: _values[field.key] ?? field.choices.first,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: field.label,
                          helperText: _visibilityHint(field),
                          helperMaxLines: 4,
                        ),
                        items: [
                          for (final choice in field.choices)
                            DropdownMenuItem(
                              value: choice,
                              child: Text(
                                choice,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          if (field.key == 'visibility') {
                            setState(() {
                              _values[field.key] = value;
                            });
                          } else {
                            _values[field.key] = value;
                          }
                        },
                      )
                    : TextFormField(
                        controller: _controllers[field.key],
                        textCapitalization: switch (field.key) {
                          'title' when field.label == 'Name' =>
                            TextCapitalization.words,
                          'title' ||
                          'notes' ||
                          'interests' ||
                          'relationship' ||
                          'provider' ||
                          'shop' => TextCapitalization.sentences,
                          _ => TextCapitalization.none,
                        },
                        keyboardType: field.key == 'link'
                            ? TextInputType.url
                            : null,
                        decoration: InputDecoration(
                          labelText: field.label,
                          suffixIcon: field.date
                              ? const Icon(Icons.calendar_today)
                              : null,
                        ),
                        readOnly: field.date,
                        onTap: field.date
                            ? () => _pickDate(
                                _controllers[field.key]!,
                                field.after,
                              )
                            : null,
                        maxLines: field.key == 'notes' ? 3 : 1,
                        validator: (value) {
                          if (field.required && (value ?? '').trim().isEmpty) {
                            return 'Enter ${field.label.toLowerCase()}';
                          }
                          final after = field.after;
                          if (after != null &&
                              DateTime.tryParse(value ?? '')?.isAfter(after) !=
                                  true) {
                            return 'Choose a date after ${MaterialLocalizations.of(context).formatMediumDate(after)}';
                          }
                          return null;
                        },
                      ),
              ),
            if (widget.schedule != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.notifications_outlined),
                title: const Text('Reminder schedule'),
                subtitle: Text(_scheduleSummary),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _editReminderSchedule,
              ),
          ],
        ),
      ),
    ),
    actions: [
      if (widget.canDelete)
        TextButton(
          onPressed: () => Navigator.pop(context, deleteRequest),
          style: TextButton.styleFrom(
            foregroundColor: inkFor(const Color(0xffb42318)),
          ),
          child: const Text('Delete'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(context, {
            ..._values,
            for (final field in widget.fields)
              if (field.relation == null)
                field.key: field.choices.isEmpty
                    ? _controllers[field.key]!.text.trim()
                    : _values[field.key] ?? field.choices.first,
          });
        },
        child: const Text('Save'),
      ),
    ],
  );
}
