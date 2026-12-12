import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../app/ry_icons.dart';
import '../../data/shopping_database.dart';

/// One past occasion or birthday: what was done and what was bought.
typedef PlanHistoryEntry = ({
  /// Sorts entries oldest first, such as the year or the occurrence number.
  int order,
  String label,
  List<({String title, bool done})> tasks,
  List<HouseholdRecord> gifts,
});

/// Gifts grouped under each person's name, in the order they first appear.
/// Gifts with no person go under [unassigned].
Map<String, List<HouseholdRecord>> giftsByPerson(
  Iterable<HouseholdRecord> gifts, {
  String unassigned = 'Not for anyone yet',
}) {
  final groups = <String, List<HouseholdRecord>>{};
  for (final gift in gifts) {
    final person = (gift.fields['person'] ?? '').trim();
    (groups[person.isEmpty ? unassigned : person] ??= []).add(gift);
  }
  final missing = groups.remove(unassigned);
  return {...groups, unassigned: ?missing};
}

/// Steps back and forward through earlier years of an occasion.
class OccasionHistoryPage extends StatefulWidget {
  const OccasionHistoryPage({
    super.key,
    required this.title,
    required this.entries,
  });

  final String title;

  /// Oldest first. The page opens on the newest.
  final List<PlanHistoryEntry> entries;

  @override
  State<OccasionHistoryPage> createState() => _OccasionHistoryPageState();
}

class _OccasionHistoryPageState extends State<OccasionHistoryPage> {
  late var _index = widget.entries.length - 1;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entries[_index];
    final done = entry.tasks.where((task) => task.done).toList();
    final notDone = entry.tasks.where((task) => !task.done).toList();
    final bought = entry.gifts
        .where((gift) => {'Bought', 'Given'}.contains(gift.fields['status']))
        .toList();
    final notBought = entry.gifts
        .where((gift) => !bought.contains(gift))
        .toList();
    return Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        backgroundColor: paper,
        title: Text('${widget.title} history'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            children: [
              Row(
                children: [
                  IconButton.outlined(
                    tooltip: 'Earlier',
                    onPressed: _index == 0
                        ? null
                        : () => setState(() => _index--),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      liveRegion: true,
                      child: Text(
                        entry.label,
                        textAlign: TextAlign.center,
                        style: pageHeading.copyWith(fontSize: 24),
                      ),
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: 'Later',
                    onPressed: _index == widget.entries.length - 1
                        ? null
                        : () => setState(() => _index++),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${_index + 1} of ${widget.entries.length}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: muted),
                ),
              ),
              const SettingsLabel('Gifts'),
              if (entry.gifts.isEmpty)
                const Text('No gifts saved.', style: TextStyle(color: muted))
              else
                for (final MapEntry(key: person, value: gifts) in giftsByPerson(
                  [...bought, ...notBought],
                ).entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SettingsGroup(
                      children: [
                        ListTile(
                          dense: true,
                          title: Text(
                            person,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        for (final gift in gifts)
                          ListTile(
                            leading: const RyIconTile(
                              'section-gifts',
                              size: 32,
                            ),
                            title: Text(gift.fields['title'] ?? ''),
                            subtitle: Text(
                              bought.contains(gift)
                                  ? gift.fields['status']!
                                  : 'Not bought',
                            ),
                          ),
                      ],
                    ),
                  ),
              const SettingsLabel('Tasks'),
              if (entry.tasks.isEmpty)
                const Text('No tasks saved.', style: TextStyle(color: muted))
              else
                SettingsGroup(
                  children: [
                    for (final task in [...done, ...notDone])
                      ListTile(
                        leading: Icon(
                          task.done
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: task.done ? pine : muted,
                        ),
                        title: Text(task.title),
                        subtitle: task.done ? null : const Text('Not done'),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
