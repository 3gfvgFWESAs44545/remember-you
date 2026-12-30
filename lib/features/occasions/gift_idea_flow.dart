import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/list_menu.dart';
import '../../app/sheet.dart';
import '../../app/face_picker.dart';
import '../../data/occasion_calendar.dart';
import '../../data/app_database.dart';
import 'occasion_art.dart';
import '../../data/occasion_plans.dart';

enum _GiftQuestion { idea, recipient, occasion }

class GiftIdeaFlow extends StatefulWidget {
  const GiftIdeaFlow({
    super.key,
    required this.people,
    required this.occasions,
    required this.household,
    this.recipient,
    this.occasionLabel,
  });

  final List<HouseholdRecord> people;
  final List<HouseholdRecord> occasions;
  final bool household;
  final HouseholdRecord? recipient;
  final String? occasionLabel;

  @override
  State<GiftIdeaFlow> createState() => _GiftIdeaFlowState();
}

class _GiftIdeaFlowState extends State<GiftIdeaFlow> {
  final _idea = TextEditingController();
  final _price = TextEditingController();
  final _shop = TextEditingController();
  final _link = TextEditingController();
  final _notes = TextEditingController();
  late final _questions = [
    _GiftQuestion.idea,
    if (widget.recipient == null) _GiftQuestion.recipient,
    if (widget.occasionLabel == null) _GiftQuestion.occasion,
  ];
  late HouseholdRecord? _recipient = widget.recipient;
  HouseholdRecord? _occasion;
  bool _birthdaySelected = false;
  bool _private = true;
  int _step = 0;

  /// Whoever it's for is in the household, so sharing it would spoil it.
  bool get _alwaysPrivate =>
      widget.household && _recipient != null && isHouseholdMember(_recipient!);

  bool get _last => _step == _questions.length - 1;
  DateTime? get _birthdayDate =>
      _recipient == null ? null : birthdayPlanDate(_recipient!, DateTime.now());

  @override
  void dispose() {
    _idea.dispose();
    _price.dispose();
    _shop.dispose();
    _link.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _continue() {
    final title = _idea.text.trim();
    if (title.isEmpty) return;
    FocusScope.of(context).unfocus();
    if (!_last) {
      setState(() => _step++);
      return;
    }
    Navigator.of(context).pop({
      'title': title,
      'status': 'Idea',
      'visibility': _private || _alwaysPrivate
          ? 'Private surprise'
          : 'Household',
      if (_recipient case final recipient?) ...{
        'person': recipient.fields['title']!,
        'personId': '${recipient.id}',
      },
      if (_occasion case final occasion?) ...{
        'occasion': occasion.fields['title']!,
        'occasionId': '${occasion.id}',
      },
      if (_birthdaySelected && _birthdayDate != null) ...{
        'occasion': 'Birthday',
        'birthdayGiftYear': '${_birthdayDate!.year}',
        'occasionDate': dateValue(_birthdayDate!),
      },
      if (_price.text.trim().isNotEmpty) 'cost': _price.text.trim(),
      if (_shop.text.trim().isNotEmpty) 'shop': _shop.text.trim(),
      if (_link.text.trim().isNotEmpty) 'link': _link.text.trim(),
      if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
    });
  }

  Widget _choices({
    required List<HouseholdRecord> options,
    required HouseholdRecord? selected,
    required ValueChanged<HouseholdRecord?> onSelect,
    required String skip,
    bool people = false,
  }) => people
      ? FacePicker(
          options: [
            for (final option in options)
              FaceOption(
                label: option.fields['title']!,
                selected: selected?.id == option.id,
                onTap: () => onSelect(option),
              ),
            FaceOption(
              label: skip,
              icon: Icons.help_outline_rounded,
              colour: AreaColour.admin,
              selected: selected == null,
              onTap: () => onSelect(null),
            ),
          ],
        )
      : Column(
          children: [
            if (!people && _birthdayDate != null)
              _choice(
                label: 'Birthday',
                selected: _birthdaySelected,
                leading: const OccasionArtwork(
                  art: OccasionArt.birthday,
                  size: 36,
                ),
                onTap: () => setState(() {
                  _occasion = null;
                  _birthdaySelected = true;
                }),
              ),
            for (final option in options)
              _choice(
                label: option.fields['title']!,
                selected: selected?.id == option.id,
                leading: people
                    ? CircleAvatar(
                        backgroundColor: accentSoft,
                        foregroundColor: accent,
                        child: Text(
                          option.fields['title']!.characters.first
                              .toUpperCase(),
                        ),
                      )
                    : OccasionArtwork(
                        art: OccasionArt.forRecord(option.fields),
                        size: 36,
                      ),
                onTap: () => onSelect(option),
              ),
            _choice(
              label: skip,
              selected: selected == null && (people || !_birthdaySelected),
              leading: Icon(
                people ? Icons.person_outline : Icons.lightbulb_outline,
              ),
              onTap: () => onSelect(null),
            ),
          ],
        );

  Widget _choice({
    required String label,
    required bool selected,
    required Widget leading,
    required VoidCallback onTap,
  }) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    shape: RoundedRectangleBorder(
      borderRadius: cardRadius,
      side: BorderSide(color: selected ? accent : rule),
    ),
    child: ListTile(
      selected: selected,
      leading: leading,
      title: Text(label),
      trailing: selected ? Icon(Icons.check_rounded, color: coral) : null,
      onTap: onTap,
    ),
  );

  Widget _details() => Column(
    children: [
      Card(
        margin: const EdgeInsets.only(top: 8, bottom: 10),
        color: accentSoft,
        child: _alwaysPrivate
            ? ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('Private surprise'),
                subtitle: Text(
                  'Only on this phone, so ${_recipient!.fields['title']} '
                  'won’t see it.',
                ),
              )
            : widget.household
            ? SwitchListTile(
                secondary: Icon(
                  _private ? Icons.lock_outline : Icons.people_outline,
                ),
                title: Text(
                  _private ? 'Private surprise' : 'Shared with household',
                ),
                subtitle: Text(
                  _private
                      ? 'Only on this device. Use for gifts your household should not see.'
                      : 'Household members can see this gift and update its progress.',
                ),
                value: _private,
                onChanged: (value) => setState(() => _private = value),
              )
            : const ListTile(
                leading: Icon(Icons.lock_outline),
                title: Text('Private surprise'),
              ),
      ),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _showDetails,
          icon: const Icon(Icons.tune_rounded),
          label: const Text('Add more details'),
        ),
      ),
    ],
  );

  Future<void> _showDetails() async {
    // What's typed is kept as it's typed, so closing it is always Done.
    await showSheet<void>(
      context,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ListSheet(
          title: 'More gift details',
          tall: true,
          footer: FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            child: const Text('Done'),
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _price,
                  decoration: const InputDecoration(
                    labelText: 'What’s the price?',
                    hintText: 'Budget or price',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _shop,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Which shop?'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _link,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Have a link?',
                    hintText: 'Website URL',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notes,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Anything to remember?',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final question = _questions[_step];
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) setState(() => _step--);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Gift idea'),
          leading: BackButton(onPressed: () => Navigator.maybePop(context)),
          actions: [
            IconButton(
              tooltip: 'Cancel gift idea',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        body: ColoredBox(
          color: paper,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                      child: Semantics(
                        label: 'Step ${_step + 1} of ${_questions.length}',
                        child: Row(
                          children: [
                            for (
                              var index = 0;
                              index < _questions.length;
                              index++
                            )
                              Expanded(
                                child: Container(
                                  height: 5,
                                  margin: EdgeInsets.only(
                                    right: index < _questions.length - 1
                                        ? 8
                                        : 0,
                                  ),
                                  decoration: BoxDecoration(
                                    color: index <= _step ? coral : rule,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        key: ValueKey(question),
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                        children: [
                          Text(
                            switch (question) {
                              _GiftQuestion.idea => 'What’s the gift idea?',
                              _GiftQuestion.recipient => 'Who’s it for?',
                              _GiftQuestion.occasion =>
                                'Is it for an occasion?',
                            },
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 18),
                          switch (question) {
                            _GiftQuestion.idea => TextFormField(
                              controller: _idea,
                              textInputAction: TextInputAction.done,
                              textCapitalization: TextCapitalization.sentences,
                              onFieldSubmitted: (_) => _continue(),
                              decoration: const InputDecoration(
                                labelText: 'Gift idea name',
                                hintText: 'e.g. A pottery class',
                              ),
                            ),
                            _GiftQuestion.recipient => _choices(
                              options: widget.people,
                              selected: _recipient,
                              onSelect: (person) => setState(() {
                                if (person?.id != _recipient?.id) {
                                  _birthdaySelected = false;
                                }
                                _recipient = person;
                              }),
                              skip: 'Decide later',
                              people: true,
                            ),
                            _GiftQuestion.occasion => _choices(
                              options: widget.occasions,
                              selected: _occasion,
                              onSelect: (occasion) => setState(() {
                                _occasion = occasion;
                                _birthdaySelected = false;
                              }),
                              skip: 'Just an idea',
                            ),
                          },
                          if (widget.recipient case final recipient?)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text('For ${recipient.fields['title']}'),
                            ),
                          if (widget.occasionLabel case final label?)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(label),
                            ),
                          if (_last) _details(),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 6, 24, 18),
                      child: SizedBox(
                        width: double.infinity,
                        child: ValueListenableBuilder(
                          valueListenable: _idea,
                          builder: (context, value, _) => FilledButton(
                            onPressed: value.text.trim().isEmpty
                                ? null
                                : _continue,
                            child: Text(_last ? 'Save gift idea' : 'Continue'),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
