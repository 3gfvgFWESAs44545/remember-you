import 'package:material_ui/material_ui.dart';

import '../../app/festive_art.dart';
import '../../app/painted_tile.dart';
import '../../app/design.dart';
import '../../app/face_picker.dart';
import '../../data/app_database.dart';
import '../../data/keep_in_touch.dart';
import '../../log_error.dart';
import 'birthday_fields.dart';

/// Puts whoever uses this phone on the household's People list, or changes
/// their details once they're on it. Returns true once saved.
Future<bool> showAboutYou(BuildContext context, AppDatabase database) async {
  final me = await database.loadMyself();
  final name = await database.readSetting(householdLoginKey) ?? '';
  final people = me != null
      ? const <HouseholdRecord>[]
      : [
          for (final person in await database.loadRecords(RecordKind.people))
            if (!isHouseholdMember(person)) person,
        ];
  if (!context.mounted) return false;
  final id = await Navigator.of(context, rootNavigator: true).push<int>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => AboutYouPage(
        database: database,
        memberName: name,
        me: me,
        people: people,
      ),
    ),
  );
  if (id == null) return false;
  // Someone might have been keeping in touch with you on this phone.
  await database.stopKeepingInTouch(id);
  return true;
}

class AboutYouPage extends StatefulWidget {
  const AboutYouPage({
    super.key,
    required this.database,
    required this.memberName,
    this.me,
    this.people = const [],
  });

  final AppDatabase database;

  /// What the household calls them, from when they joined.
  final String memberName;

  /// Their person, when they're already on the list.
  final HouseholdRecord? me;

  /// People who might be them, added by someone before they joined.
  final List<HouseholdRecord> people;

  @override
  State<AboutYouPage> createState() => _AboutYouPageState();
}

class _AboutYouPageState extends State<AboutYouPage> {
  final _name = TextEditingController();
  final _year = TextEditingController();
  final _interests = TextEditingController();
  int? _day;
  int? _month;

  /// The person on the list who is them.
  HouseholdRecord? _person;
  bool _showEveryone = false;
  bool _saving = false;

  static String _first(String name) =>
      name.trim().toLowerCase().split(RegExp(r'\s+')).first;

  late final _matches = [
    for (final person in widget.people)
      if (widget.memberName.isNotEmpty &&
          _first(person.fields['title'] ?? '') == _first(widget.memberName))
        person,
  ];

  @override
  void initState() {
    super.initState();
    _fill(widget.me ?? (_matches.length == 1 ? _matches.single : null));
  }

  /// Starts from what's already saved about [person].
  void _fill(HouseholdRecord? person) {
    final fields = person?.fields ?? const <String, String>{};
    final date = DateTime.tryParse(fields['date'] ?? '');
    _person = person;
    _name.text = fields['title'] ?? widget.memberName;
    _interests.text = fields['interests'] ?? '';
    _day = date?.day;
    _month = date?.month;
    _year.text = date == null || date.year <= unknownBirthYear
        ? ''
        : '${date.year}';
  }

  @override
  void dispose() {
    _name.dispose();
    _year.dispose();
    _interests.dispose();
    super.dispose();
  }

  void _message(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _save() async {
    final name = _name.text.trim();
    final birthday = birthdayValue(_day, _month, _year.text);
    final year = int.tryParse(_year.text.trim());
    final today = DateTime.now();
    if (name.isEmpty) return _message('Add your name first.');
    if (birthday == null) {
      return _message('Add the day and month of your birthday.');
    }
    if (_year.text.trim().isNotEmpty &&
        (year == null ||
            year <= unknownBirthYear ||
            DateTime.parse(birthday).isAfter(today))) {
      return _message('Check the year, or leave it blank.');
    }
    setState(() => _saving = true);
    try {
      final id = await widget.database.saveMyself({
        'title': name,
        'date': birthday,
        'interests': _interests.text.trim(),
      }, person: _person);
      if (mounted) Navigator.pop(context, id);
    } on StaleRecordException {
      // A sync brought in someone else's change while this was open.
      final latest = (await widget.database.loadRecords(
        RecordKind.people,
      )).where((person) => person.id == _person?.id).firstOrNull;
      if (!mounted) return;
      setState(() {
        _saving = false;
        _person = latest;
      });
      _message('Someone just changed these details. Tap Save again.');
    } catch (error, stack) {
      logError(error, stack);
      if (!mounted) return;
      setState(() => _saving = false);
      _message('Could not save. Try again.');
    }
  }

  Widget _alreadyListed() {
    final shown = _showEveryone ? widget.people : _matches;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SettingsLabel('Has someone already added you?'),
        FacePicker(
          key: const ValueKey('about-you-people'),
          options: [
            for (final person in shown)
              FaceOption(
                label: person.fields['title'] ?? '',
                selected: _person?.id == person.id,
                onTap: () => setState(() => _fill(person)),
              ),
            if (shown.length < widget.people.length)
              FaceOption(
                label: 'Show everyone',
                icon: Icons.people_outline_rounded,
                colour: AreaColour.admin,
                selected: false,
                onTap: () => setState(() => _showEveryone = true),
              ),
            FaceOption(
              label: 'No, I’m new',
              icon: Icons.person_add_alt_1_outlined,
              colour: AreaColour.ink,
              selected: _person == null,
              onTap: () => setState(() => _fill(null)),
            ),
          ],
        ),
        const SizedBox(height: 18),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: paper,
    appBar: AppBar(
      backgroundColor: paper,
      leading: const CloseButton(),
      title: const Text('About you'),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Semantics(
                header: true,
                child: Text(
                  widget.me == null ? 'Add yourself' : 'Your details',
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Your household sees your birthday and what you’re into, so '
                'they know when to buy for you.',
                style: TextStyle(color: muted),
              ),
              if (widget.people.isNotEmpty)
                _alreadyListed()
              else
                const SizedBox(height: 18),
              TextField(
                key: const ValueKey('about-you-name'),
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Your name'),
              ),
              const SettingsLabel('Your birthday'),
              BirthdayFields(
                day: _day,
                month: _month,
                year: _year,
                onDay: (value) => setState(() => _day = value),
                onMonth: (value) => setState(() => _month = value),
              ),
              const SizedBox(height: 6),
              Text(
                'Leave the year blank if you’d rather not say your age.',
                style: TextStyle(color: muted, fontSize: 13),
              ),
              const SizedBox(height: 18),
              TextField(
                key: const ValueKey('about-you-interests'),
                controller: _interests,
                textCapitalization: TextCapitalization.sentences,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'What are you into? (optional)',
                  hintText: 'For example, gardening and crime novels',
                ),
              ),
              const SizedBox(height: 18),
              const SurpriseNote(
                'Presents anyone plans for you stay private to them, so '
                'nothing gets spoiled.',
              ),
              const SizedBox(height: 24),
              CoralButton(label: 'Save', onPressed: _saving ? null : _save),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A line with a padlock, saying who can't see something.
class SurpriseNote extends StatelessWidget {
  const SurpriseNote(this.text, {super.key, this.title});

  final String text;

  /// Makes it a bigger card, with a locked-up present beside the words.
  final String? title;

  @override
  Widget build(BuildContext context) => Container(
    padding: title == null
        ? const EdgeInsets.all(14)
        : const EdgeInsets.fromLTRB(16, 14, 8, 12),
    decoration: BoxDecoration(
      color: accentSoft,
      borderRadius: BorderRadius.circular(title == null ? 16 : 20),
    ),
    child: switch (title) {
      null => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PaintedPadlock(),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
      final title => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(text),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const FestivePicture('no-spoilers', width: 92, still: true),
        ],
      ),
    },
  );
}
