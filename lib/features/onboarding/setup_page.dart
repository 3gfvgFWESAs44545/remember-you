import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../app/extra_tools_choices.dart';
import '../../data/extra_tools.dart';
import '../../data/occasion_calendar.dart';
import '../../data/workspace_setup.dart';
import '../../sync/household_sync.dart';

enum _Step { welcome, mode, github, people, occasions, ready }

class SetupPage extends StatefulWidget {
  const SetupPage({
    super.key,
    required this.onFinish,
    required this.onJoinHousehold,
    this.onRestore,
  });

  final Future<void> Function(WorkspaceSetup setup, String? repository)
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
  final _presets = {OccasionPreset.christmas};
  DateTime? _anniversary;
  ExtraTools _tools = allExtraTools;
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
    if (step == _Step.mode) _repository = null;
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

  Future<void> _selectHousehold({required bool join}) async {
    if (_saving || !_githubForm.currentState!.validate()) return;
    final repository = _githubRepository.text.trim().toLowerCase();
    FocusScope.of(context).unfocus();
    if (join) {
      await _saveSetup(() => widget.onJoinHousehold(repository));
    } else {
      setState(() {
        _repository = repository;
        _step = _Step.people;
      });
    }
  }

  Future<void> _finish() => _saveSetup(
    () => widget.onFinish((
      people: List.unmodifiable(_people),
      presets: Set.unmodifiable(_presets),
      anniversary: _anniversary,
      tools: _tools,
    ), _repository),
  );

  Future<void> _saveSetup(Future<void> Function() save) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await save();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not finish setup. Try again.')),
      );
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
      _Step.people => _repository == null ? _Step.mode : _Step.github,
      _Step.occasions => _Step.people,
      _Step.ready => _Step.occasions,
      _Step.welcome => null,
    };
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: blushWash),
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

  Widget _welcome(double height) => Stack(
    children: [
      Positioned.fill(
        child: Image.asset(
          'assets/art/welcome.png',
          alignment: Alignment.bottomCenter,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
      ),
      const Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x55140e2f),
                Colors.transparent,
                Color(0xcb17132e),
              ],
              stops: [0, .64, 1],
            ),
          ),
        ),
      ),
      ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 42, 26, 25),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                children: [
                  const Icon(
                    Icons.favorite_border_rounded,
                    color: Color(0xffff9a9c),
                    size: 54,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Remember\nYou',
                    textAlign: TextAlign.center,
                    style: editorial.copyWith(
                      color: Colors.white,
                      fontSize: 64,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Remember special days,\nplan thoughtful gifts, and share the joy.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
              CoralButton(
                label: 'Get started',
                onPressed: () => _go(_Step.mode),
              ),
            ],
          ),
        ),
      ),
    ],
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
                    _heading('How would you like\nto use Remember You?'),
                    const SizedBox(height: 28),
                    _option(
                      Icons.person_outline_rounded,
                      'Just for me',
                      'Keep everything on this device. No account needed.',
                      () => _go(_Step.people),
                    ),
                    const SizedBox(height: 14),
                    _option(
                      Icons.groups_outlined,
                      'With my household',
                      'Share lists, occasions and gift planning with family or a partner.',
                      () => _go(_Step.github),
                      featured: true,
                    ),
                  ],
                  _Step.github => [
                    const Icon(Icons.cloud_sync_outlined, color: ink, size: 58),
                    const SizedBox(height: 13),
                    _heading(
                      'Connect with GitHub',
                      'Use a private GitHub repository to sync your household across devices.',
                    ),
                    const SizedBox(height: 28),
                    Form(
                      key: _githubForm,
                      child: TextFormField(
                        controller: _githubRepository,
                        enabled: !_saving,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          labelText: 'GitHub repository',
                          hintText: 'owner/household-data',
                          prefixIcon: Icon(Icons.lock_outline_rounded),
                        ),
                        validator: (value) =>
                            GitHubHouseholdSync.validRepository(value ?? '')
                            ? null
                            : 'Enter a separate data repository as owner/name',
                      ),
                    ),
                    const SizedBox(height: 14),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.check_circle_rounded, color: pine),
                      title: Text(
                        'Use a separate repository for household data.',
                      ),
                    ),
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.check_circle_rounded, color: pine),
                      title: Text(
                        'Start planning offline and sync when you’re ready.',
                      ),
                    ),
                  ],
                  _Step.people => [
                    _heading(
                      'Add the people\nyou buy for',
                      'Add family, friends and anyone with special days to remember.',
                    ),
                    const SizedBox(height: 24),
                    for (final (index, person) in _people.indexed)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xffefdef7),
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
                        suffixIcon: IconButton(
                          onPressed: _addPerson,
                          tooltip: 'Add person',
                          icon: const Icon(Icons.person_add_alt_1_outlined),
                        ),
                      ),
                    ),
                  ],
                  _Step.occasions => [
                    _heading(
                      'Which occasions do\nyou want to track?',
                      'Choose the dates you’d like to start with.',
                    ),
                    const SizedBox(height: 24),
                    for (final preset in OccasionPreset.values)
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: CheckboxListTile(
                          secondary: Icon(
                            switch (preset) {
                              OccasionPreset.christmas => Icons.park_rounded,
                              OccasionPreset.easter => Icons.egg_outlined,
                              OccasionPreset.mothersDay =>
                                Icons.local_florist_outlined,
                              OccasionPreset.fathersDay =>
                                Icons.card_giftcard_outlined,
                            },
                            color: preset == OccasionPreset.christmas
                                ? pine
                                : coral,
                          ),
                          title: Text(
                            preset.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(preset.description),
                          value: _presets.contains(preset),
                          onChanged: (value) => setState(() {
                            if (value == true) {
                              _presets.add(preset);
                            } else {
                              _presets.remove(preset);
                            }
                          }),
                        ),
                      ),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.cake_outlined, color: coral),
                        title: const Text('Birthdays'),
                        subtitle: Text(
                          _people.any((person) => person.birthday != null)
                              ? 'Saved birthdays will appear on Home as they approach.'
                              : 'Add a birthday in People to see it on Home.',
                        ),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        leading: const Icon(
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
                  ],
                  _Step.ready => [
                    const HouseholdIllustration(height: 118),
                    const SizedBox(height: 10),
                    _heading(
                      'You’re all set!',
                      _repository == null
                          ? 'Your personal space is ready.'
                          : 'Your household can start planning. Sync from Settings when you’re ready.',
                    ),
                    const SizedBox(height: 24),
                    _readySummary(),
                    const SizedBox(height: 16),
                    const Text(
                      'Show in Lists',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Card(
                      child: ExtraToolsChoices(
                        tools: _tools,
                        onChanged: _saving
                            ? null
                            : (tools) => setState(() => _tools = tools),
                      ),
                    ),
                  ],
                  _Step.welcome => const <Widget>[],
                },
              ],
            ),
            if (_step == _Step.github)
              Padding(
                padding: const EdgeInsets.only(top: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: ink,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: _saving
                          ? null
                          : () => _selectHousehold(join: false),
                      child: const Text('Set up a new household'),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => _selectHousehold(join: true),
                      child: const Text('Join an existing household'),
                    ),
                  ],
                ),
              ),
            if (_step == _Step.people ||
                _step == _Step.occasions ||
                _step == _Step.ready)
              Padding(
                padding: const EdgeInsets.only(top: 30),
                child: CoralButton(
                  label: _step == _Step.ready ? 'Go to my home' : 'Next',
                  onPressed: _saving
                      ? null
                      : () {
                          switch (_step) {
                            case _Step.people:
                              _addPerson();
                              _go(_Step.occasions);
                            case _Step.occasions:
                              _go(_Step.ready);
                            case _Step.ready:
                              _finish();
                            default:
                              break;
                          }
                        },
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
                    const Text(
                      'You can open a household later from Settings.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: plum, fontSize: 13),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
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
    ];
    return Card(
      child: Column(
        children: [
          for (final (index, (label, description)) in rows.indexed) ...[
            if (index > 0) const Divider(height: 1, indent: 52, endIndent: 14),
            ListTile(
              dense: true,
              leading: const Icon(Icons.check_circle_rounded, color: pine),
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
      _Step.people => 1 + extra,
      _Step.occasions => 2 + extra,
      _Step.ready => 3 + extra,
      _ => -1,
    };
    if (index < 0) return const SizedBox.shrink();
    final count = 4 + extra;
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
                color: dot == index ? coral : const Color(0xffe7b8c3),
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
              ? const Color(0xffffe1e8)
              : const Color(0xffefdef7),
          child: Icon(icon, color: featured ? coral : plum),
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
