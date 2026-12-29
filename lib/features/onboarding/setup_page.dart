import 'package:material_ui/material_ui.dart';
import '../household/household_code_join.dart';
import '../household/household_code_qr.dart';
import '../household/household_owner_setup_page.dart';
import '../../sync/household_code.dart';
import '../life_admin/life_admin_artwork.dart';
import '../occasions/occasion_art.dart';

import '../../app/app_look.dart';
import '../../app/date_style.dart';
import '../../app/design.dart';
import '../../app/palette.dart';
import '../../data/extra_tools.dart';
import '../../data/occasion_calendar.dart';
import '../../data/workspace_setup.dart';
import '../../log_error.dart';

enum _Step { welcome, mode, github, occasions, people, lifeAdmin, lists, ready }

class SetupPage extends StatefulWidget {
  const SetupPage({
    super.key,
    required this.onFinish,
    required this.onJoinHousehold,
    this.onRestore,
  });

  final Future<void> Function(
    WorkspaceSetup setup,
    String? repository,
    String? firstSyncToken,
  )
  onFinish;
  final Future<void> Function(String repository) onJoinHousehold;
  final Future<void> Function(BuildContext)? onRestore;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  var _step = _Step.welcome;
  final _people = <SetupPerson>[];
  final _name = TextEditingController();
  final _setupScroll = ScrollController(keepScrollOffset: false);
  final _githubForm = GlobalKey<FormState>();
  final _githubRepository = TextEditingController();
  String? _repository;
  String? _ownerToken;
  var _region = americanDates.value ? SetupRegion.us : SetupRegion.uk;
  late final _presets = {..._region.recommended};
  DateTime? _anniversary;
  final _lifeAdmin = <String, DateTime>{};
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _setupScroll.dispose();
    _githubRepository.dispose();
    super.dispose();
  }

  void _go(_Step step) => setState(() {
    _step = step;
    if (step == _Step.mode) {
      _repository = null;
      _ownerToken = null;
    }
  });

  void _addPerson() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() {
      _people.add((name: name, birthday: null));
      _name.clear();
    });
  }

  Future<void> _pickBirthday(int index, SetupPerson person) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final birthday = await showDatePicker(
      context: context,
      helpText: '${person.name}’s birthday',
      firstDate: DateTime(1900),
      lastDate: today,
      initialDate: person.birthday ?? today,
    );
    if (birthday != null && mounted) {
      setState(() => _people[index] = (name: person.name, birthday: birthday));
    }
  }

  Future<void> _joinWithCode() async {
    if (_saving || !_githubForm.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final repository = await joinFromHouseholdText(
      context,
      _githubRepository.text,
    );
    if (repository == null || !mounted) return;
    await _saveSetup(() => widget.onJoinHousehold(repository));
  }

  /// Takes the owner through GitHub one step at a time, then carries on with
  /// the same setup steps as someone on their own.
  Future<void> _startHousehold() async {
    if (_saving) return;
    final started = await startHousehold(context);
    if (started == null || !mounted) return;
    setState(() {
      _repository = started.repository;
      _ownerToken = started.token;
      _step = _Step.occasions;
    });
  }

  /// Scans a household code and joins that household straight away.
  Future<void> _scanToJoin() async {
    if (_saving) return;
    final text = await scanHouseholdCode(context);
    if (text == null || !mounted) return;
    final repository = await joinFromHouseholdText(context, text);
    if (repository == null || !mounted) return;
    await _saveSetup(() => widget.onJoinHousehold(repository));
  }

  String? get _firstSyncToken => _repository == null ? null : _ownerToken;

  Future<void> _finish() => _saveSetup(
    () => widget.onFinish(
      (
        people: List.unmodifiable(_people),
        presets: Set.unmodifiable(_presets),
        anniversary: _anniversary,
        tools: allExtraTools,
        lifeAdmin: Map.unmodifiable(_lifeAdmin),
      ),
      _repository,
      _firstSyncToken,
    ),
  );

  Future<void> _saveSetup(Future<void> Function() save) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await save();
    } catch (error, stack) {
      logError(error, stack);
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not finish setup. Try again.')),
      );
    }
  }

  void _chooseRegion(SetupRegion region) => setState(() {
    _region = region;
    _presets
      ..clear()
      ..addAll(region.recommended);
    _lifeAdmin.removeWhere((title, _) => !region.offersLifeAdmin(title));
  });

  Future<void> _pickLifeAdminDate(String title) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final current = _lifeAdmin[title];
    final date = await showDatePicker(
      context: context,
      helpText: lifeAdminRecurrence(title) == 'One-off'
          ? '$title: when?'
          : '$title: next due',
      firstDate: today,
      lastDate: DateTime(2200, 12, 31),
      initialDate: current ?? today,
    );
    if (date != null && mounted) setState(() => _lifeAdmin[title] = date);
  }

  /// Moves on from this step without keeping anything chosen on it.
  void _skip() {
    switch (_step) {
      case _Step.occasions:
        setState(() {
          _presets.clear();
          _anniversary = null;
        });
        _go(_Step.people);
      case _Step.people:
        setState(() {
          _people.clear();
          _name.clear();
        });
        _go(_Step.lifeAdmin);
      case _Step.lifeAdmin:
        setState(_lifeAdmin.clear);
        _go(_Step.lists);
      default:
        break;
    }
  }

  void _next() {
    switch (_step) {
      case _Step.occasions:
        _go(_Step.people);
      case _Step.people:
        _addPerson();
        _go(_Step.lifeAdmin);
      case _Step.lifeAdmin:
        _go(_Step.lists);
      case _Step.lists:
        _go(_Step.ready);
      case _Step.ready:
        _finish();
      default:
        break;
    }
  }

  Future<void> _pickAnniversary() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final current = _anniversary;
    final date = await showDatePicker(
      context: context,
      helpText: 'Next anniversary',
      firstDate: today,
      lastDate: DateTime(2200, 12, 31),
      initialDate: current != null && !current.isBefore(today)
          ? current
          : today,
    );
    if (date != null && mounted) setState(() => _anniversary = date);
  }

  @override
  Widget build(BuildContext context) {
    final welcome = _step == _Step.welcome;
    final back = switch (_step) {
      _Step.mode => _Step.welcome,
      _Step.github => _Step.mode,
      _Step.occasions => _repository == null ? _Step.mode : _Step.github,
      _Step.people => _Step.occasions,
      _Step.lifeAdmin => _Step.people,
      _Step.lists => _Step.lifeAdmin,
      _Step.ready => _Step.lists,
      _Step.welcome => null,
    };
    return Scaffold(
      body: ColoredBox(
        color: paper,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) {
              final framed = viewport.maxWidth >= 540;
              final verticalInset = framed
                  ? (viewport.maxHeight * .025).clamp(8.0, 28.0).toDouble()
                  : 0.0;
              final height = (viewport.maxHeight - 2 * verticalInset)
                  .clamp(
                    welcome ? 610.0 : 510.0,
                    framed ? 790.0 : double.infinity,
                  )
                  .toDouble();
              final scroll = Scrollbar(
                key: ValueKey(_step),
                controller: _setupScroll,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _setupScroll,
                  padding: EdgeInsets.symmetric(
                    horizontal: framed ? 28 : 0,
                    vertical: verticalInset,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 434),
                      child: Container(
                        constraints: BoxConstraints(minHeight: height),
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: welcome ? const Color(0xff211b42) : porcelain,
                          borderRadius: BorderRadius.circular(framed ? 32 : 0),
                          boxShadow: framed
                              ? const [
                                  BoxShadow(
                                    color: Color(0x333a2359),
                                    blurRadius: 38,
                                    offset: Offset(0, 17),
                                  ),
                                ]
                              : null,
                        ),
                        child: welcome
                            ? _welcome(height)
                            : _setup(height, back!),
                      ),
                    ),
                  ),
                ),
              );
              return ScrollConfiguration(
                behavior: ScrollConfiguration.of(
                  context,
                ).copyWith(scrollbars: false),
                child: scroll,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _welcome(double height) => ColoredBox(
    color: paper,
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(26, 42, 26, 25),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              children: [
                const SizedBox(height: 24),
                AppIconPreview(colour: appLook.value.icon, size: 96),
                const SizedBox(height: 22),
                Text(
                  'Remember You',
                  textAlign: TextAlign.center,
                  style: pageHeading.copyWith(fontSize: 38),
                ),
                const SizedBox(height: 14),
                Text(
                  'Remember special days,\nplan thoughtful gifts, and share the joy.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 16, height: 1.45),
                ),
              ],
            ),
            CoralButton(label: 'Get started', onPressed: () => _go(_Step.mode)),
          ],
        ),
      ),
    ),
  );

  Widget _setup(double height, _Step back) => LandscapeBackdrop(
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 26),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: _saving ? null : () => _go(back),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Expanded(child: Center(child: _progress())),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 23),
                ...switch (_step) {
                  _Step.mode => [
                    _heading(
                      'Joining someone’s\nhousehold?',
                      'If someone you live with already uses Remember You, '
                          'ask them to show their household QR code.',
                    ),
                    const SizedBox(height: 24),
                    if (canScanHouseholdCode) ...[
                      _option(
                        Icons.qr_code_scanner_rounded,
                        'Scan their household code',
                        'Point your camera at the QR code on their phone.',
                        _scanToJoin,
                        featured: true,
                      ),
                      const SizedBox(height: 14),
                    ],
                    _option(
                      Icons.person_outline_rounded,
                      'No, set up on my own',
                      'Keep everything on this phone. No account needed. '
                          'You can start or join a household later in '
                          'Settings.',
                      () => _go(_Step.occasions),
                      featured: !canScanHouseholdCode,
                    ),
                    const SizedBox(height: 14),
                    TextButton(
                      key: const ValueKey('paste-household-code'),
                      onPressed: _saving ? null : () => _go(_Step.github),
                      child: const Text(
                        'Got a code in a message, or starting a new household?',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                  _Step.github => [
                    Icon(Icons.cloud_sync_outlined, color: ink, size: 58),
                    const SizedBox(height: 13),
                    _heading(
                      'Household',
                      'Share plans, gifts and lists with a partner or family.',
                    ),
                    const SizedBox(height: 18),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Joining someone?',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Paste the household code they sent you.',
                            ),
                            const SizedBox(height: 10),
                            Form(
                              key: _githubForm,
                              child: TextFormField(
                                controller: _githubRepository,
                                enabled: !_saving,
                                autocorrect: false,
                                enableSuggestions: false,
                                decoration: const InputDecoration(
                                  labelText: 'Household code',
                                  prefixIcon: Icon(Icons.lock_outline_rounded),
                                ),
                                validator: (value) =>
                                    decodeHouseholdCode(value ?? '') != null
                                    ? null
                                    : 'Paste the whole message or code they sent.',
                              ),
                            ),
                            const SizedBox(height: 10),
                            FilledButton(
                              key: const ValueKey('join-with-code'),
                              onPressed: _saving ? null : _joinWithCode,
                              child: const Text('Join'),
                            ),
                            if (canScanHouseholdCode)
                              TextButton.icon(
                                onPressed: _saving ? null : _scanToJoin,
                                icon: const Icon(Icons.qr_code_scanner_rounded),
                                label: const Text('Scan a QR code instead'),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Starting a new household?',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'We’ll take you through it one step at a time. '
                              'You’ll need a free GitHub account, and it takes '
                              'about five minutes.',
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              key: const ValueKey('start-household'),
                              onPressed: _saving ? null : _startHousehold,
                              icon: const Icon(Icons.add_home_outlined),
                              label: const Text('Start a new household'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  _Step.occasions => [
                    _heading(
                      'Which occasions should\nwe remind you about?',
                      'Pick where you live and we’ll tick the usual ones. '
                          'Untick anything you don’t mark.',
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: SegmentedButton<SetupRegion>(
                        key: const ValueKey('setup-region'),
                        segments: [
                          for (final region in SetupRegion.values)
                            ButtonSegment(
                              value: region,
                              label: Text(region.label),
                            ),
                        ],
                        selected: {_region},
                        onSelectionChanged: (selected) =>
                            _chooseRegion(selected.single),
                      ),
                    ),
                    const SizedBox(height: 18),
                    for (final preset in _region.recommended)
                      _occasionChoice(preset),
                    Card(
                      child: ListTile(
                        leading: Icon(
                          Icons.favorite_border_rounded,
                          color: coral,
                        ),
                        title: const Text(
                          'Anniversary',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          _anniversary == null
                              ? 'Choose the next date · yearly'
                              : '${MaterialLocalizations.of(context).formatShortDate(_anniversary!)} · yearly',
                        ),
                        trailing: _anniversary == null
                            ? const Icon(Icons.chevron_right_rounded)
                            : IconButton(
                                tooltip: 'Remove anniversary',
                                onPressed: () =>
                                    setState(() => _anniversary = null),
                                icon: const Icon(Icons.close),
                              ),
                        onTap: _pickAnniversary,
                      ),
                    ),
                    Card(
                      child: ListTile(
                        leading: Icon(Icons.cake_outlined, color: coral),
                        title: const Text('Birthdays'),
                        subtitle: const Text('Add birthdays on the next step.'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'More occasions',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      key: const ValueKey('more-occasions'),
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final preset in _region.more)
                          FilterChip(
                            avatar: Icon(
                              OccasionArt.forTitle(preset.title).icon,
                              size: 18,
                            ),
                            label: Text(preset.title),
                            selected: _presets.contains(preset),
                            onSelected: (selected) => setState(
                              () => selected
                                  ? _presets.add(preset)
                                  : _presets.remove(preset),
                            ),
                          ),
                      ],
                    ),
                  ],
                  _Step.people => [
                    _heading(
                      'Who matters most?',
                      'Add the family and friends you buy gifts for, or at '
                          'least want to wish a happy birthday.',
                    ),
                    const SizedBox(height: 24),
                    for (final (index, person) in _people.indexed)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: washFor(const Color(0xffefdef7)),
                            child: Text(
                              person.name.characters.first.toUpperCase(),
                            ),
                          ),
                          title: Text(
                            person.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            person.birthday == null
                                ? 'Add birthday (optional)'
                                : MaterialLocalizations.of(
                                    context,
                                  ).formatShortMonthDay(person.birthday!),
                          ),
                          onTap: () => _pickBirthday(index, person),
                          trailing: IconButton(
                            tooltip: 'Remove ${person.name}',
                            onPressed: () =>
                                setState(() => _people.removeAt(index)),
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addPerson(),
                      decoration: InputDecoration(
                        labelText: 'Name',
                        hintText: 'Mum, Grandad, Sam…',
                        suffixIcon: IconButton(
                          onPressed: _addPerson,
                          tooltip: 'Add person',
                          icon: const Icon(Icons.person_add_alt_1_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Tap someone to add their birthday. Gift ideas, '
                      'interests and sizes can wait until later.',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  ],
                  _Step.lifeAdmin => [
                    _heading(
                      'Any life admin to\nkeep on top of?',
                      'Tap anything with a date coming up and we’ll remind '
                          'you a month before.',
                    ),
                    const SizedBox(height: 20),
                    for (final title in lifeAdminPresets.keys)
                      if (_region.offersLifeAdmin(title))
                        _lifeAdminChoice(title),
                  ],
                  _Step.lists => [
                    _heading(
                      'Lists for everything else',
                      'Nothing to do here yet. These are ready whenever you '
                          'need them.',
                    ),
                    const SizedBox(height: 20),
                    _listInfo(
                      Icons.shopping_cart_outlined,
                      'Shopping list',
                      'Jot things down as you think of them. They’re sorted '
                          'by aisle, and favourites are easy to add again.',
                    ),
                    _listInfo(
                      Icons.task_alt_rounded,
                      'Tasks',
                      'To-dos and jobs that repeat, like changing the bed.',
                    ),
                    _listInfo(
                      Icons.card_giftcard_rounded,
                      'Wish list',
                      'Things you’d like yourself, for when someone asks.',
                    ),
                    _listInfo(
                      Icons.recommend_outlined,
                      'Recommendations',
                      'Films, books and places friends tell you about.',
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Shopping is on already, and so is the Wish list in a '
                      'household. Switch the others on any time with the gear '
                      'on More.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  ],
                  _Step.ready => [
                    const HouseholdIllustration(height: 118),
                    const SizedBox(height: 10),
                    _heading('You’re all set!', switch ((
                      _repository,
                      _firstSyncToken,
                    )) {
                      (null, _) =>
                        'Everything is ready. You can add, change or remove '
                            'any of it once you’re using the app.',
                      (_, null) =>
                        'Your household can start planning. Sync from Settings when you’re ready.',
                      _ => 'We’ll sync your household when you go to Home.',
                    }),
                    const SizedBox(height: 24),
                    _readySummary(),
                    if (_repository == null) ...[
                      const SizedBox(height: 12),
                      Card(
                        key: const ValueKey('household-nudge'),
                        child: ListTile(
                          leading: Icon(
                            Icons.diversity_1_outlined,
                            color: coral,
                          ),
                          title: const Text(
                            'Share it with someone close',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: const Text(
                            'When you’re ready, turn this into a household '
                            'from Settings → Personal mode → Open household. '
                            'Everything you’ve set up can come with you.',
                          ),
                        ),
                      ),
                    ],
                  ],
                  _Step.welcome => const <Widget>[],
                },
              ],
            ),
            if (_step
                case _Step.occasions ||
                    _Step.people ||
                    _Step.lifeAdmin ||
                    _Step.lists ||
                    _Step.ready)
              Padding(
                padding: const EdgeInsets.only(top: 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CoralButton(
                      label: _step == _Step.ready ? 'Go to my home' : 'Next',
                      onPressed: _saving ? null : _next,
                    ),
                    if (_step
                        case _Step.occasions ||
                            _Step.people ||
                            _Step.lifeAdmin) ...[
                      const SizedBox(height: 4),
                      TextButton(
                        key: const ValueKey('skip-step'),
                        onPressed: _saving ? null : _skip,
                        child: const Text('Skip for now'),
                      ),
                      Text(
                        switch (_step) {
                          _Step.occasions =>
                            'You can add your own occasions later in Occasions.',
                          _Step.people =>
                            'You can add people any time in People.',
                          _ => 'You can add more later in Life Admin.',
                        },
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
            if (_step == _Step.mode)
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Column(
                  children: [
                    if (widget.onRestore != null)
                      TextButton(
                        onPressed: () => widget.onRestore!(context),
                        child: const Text('Restore data'),
                      ),
                    Text(
                      'You can open a household later from Settings.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: accent, fontSize: 13),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _occasionChoice(OccasionPreset preset) => Card(
    clipBehavior: Clip.antiAlias,
    child: CheckboxListTile(
      activeColor: pine,
      secondary: Icon(
        OccasionArt.forTitle(preset.title).icon,
        color: preset == OccasionPreset.christmas ? pine : coral,
      ),
      title: Text(
        preset.title,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(preset.description),
      value: _presets.contains(preset),
      onChanged: (selected) => setState(() {
        if (selected == true) {
          _presets.add(preset);
        } else {
          _presets.remove(preset);
        }
      }),
    ),
  );

  Widget _lifeAdminChoice(String title) {
    final date = _lifeAdmin[title];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: LifeAdminArtwork(title: title, size: 40),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          date == null
              ? 'Tap to add the date'
              : MaterialLocalizations.of(context).formatShortDate(date),
        ),
        trailing: date == null
            ? const Icon(Icons.add_rounded)
            : IconButton(
                tooltip: 'Remove $title',
                onPressed: () => setState(() => _lifeAdmin.remove(title)),
                icon: const Icon(Icons.close),
              ),
        onTap: () => _pickLifeAdminDate(title),
      ),
    );
  }

  Widget _listInfo(IconData icon, String title, String description) => Card(
    child: ListTile(
      leading: CircleAvatar(
        backgroundColor: washFor(const Color(0xffefdef7)),
        child: Icon(icon, color: accent),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(description),
    ),
  );

  Widget _readySummary() {
    final occasions = [
      for (final preset in _presets) preset.title,
      if (_anniversary != null) 'Anniversary',
    ];
    final rows = <(String, String?)>[
      (
        _repository == null ? 'Personal mode' : 'Household workspace',
        _repository,
      ),
      if (_people.isNotEmpty)
        (
          '${_people.length} ${_people.length == 1 ? 'person' : 'people'} added',
          null,
        ),
      if (occasions.isNotEmpty)
        (
          '${occasions.length} ${occasions.length == 1 ? 'occasion' : 'occasions'} selected',
          occasions.join(' · '),
        ),
      if (_lifeAdmin.isNotEmpty)
        (
          '${_lifeAdmin.length} Life Admin ${_lifeAdmin.length == 1 ? 'reminder' : 'reminders'}',
          _lifeAdmin.keys.join(' · '),
        ),
    ];
    return Card(
      child: Column(
        children: [
          for (final (index, (label, description)) in rows.indexed) ...[
            if (index > 0) const Divider(height: 1, indent: 52, endIndent: 14),
            ListTile(
              dense: true,
              leading: Icon(Icons.check_circle_rounded, color: pine),
              title: Text(label),
              subtitle: description == null ? null : Text(description),
            ),
          ],
        ],
      ),
    );
  }

  Widget _progress() {
    final household = _step == _Step.github || _repository != null;
    final extra = household ? 1 : 0;
    final index = switch (_step) {
      _Step.mode => 0,
      _Step.github => 1,
      _Step.occasions => 1 + extra,
      _Step.people => 2 + extra,
      _Step.lifeAdmin => 3 + extra,
      _Step.lists => 4 + extra,
      _Step.ready => 5 + extra,
      _ => -1,
    };
    if (index < 0) return const SizedBox.shrink();
    final count = 6 + extra;
    return Semantics(
      label: 'Setup step ${index + 1} of $count',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var dot = 0; dot < count; dot++)
            Container(
              width: dot == index ? 18 : 7,
              height: 7,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: dot == index ? coral : washFor(const Color(0xffe7b8c3)),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
        ],
      ),
    );
  }

  Widget _heading(String title, [String? subtitle]) => Column(
    children: [
      Text(
        title,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 27,
          fontWeight: FontWeight.w800,
          height: 1.13,
          letterSpacing: -.8,
        ),
      ),
      if (subtitle != null) ...[
        const SizedBox(height: 11),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(height: 1.45, fontSize: 15),
        ),
      ],
    ],
  );

  Widget _option(
    IconData icon,
    String title,
    String description,
    VoidCallback onTap, {
    bool featured = false,
  }) {
    return Material(
      color: porcelain,
      elevation: 2,
      shadowColor: const Color(0x406e3c60),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: featured ? coral : Colors.white),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        leading: CircleAvatar(
          radius: 23,
          backgroundColor: featured
              ? washFor(const Color(0xffffe1e8))
              : washFor(const Color(0xffefdef7)),
          child: Icon(icon, color: featured ? coral : accent),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(description),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
