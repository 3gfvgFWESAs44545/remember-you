import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/face_picker.dart';
import '../../app/item_sheet.dart';
import '../../app/sheet.dart';
import '../../data/task_assignment.dart';

/// The faces to choose who's doing a task from, ending with "Anyone".
List<FaceOption> assigneeOptions(
  HouseholdRoster roster, {
  required String assigned,
  required ValueChanged<String> onChanged,
}) => [
  for (final member in roster.choices(assigned))
    FaceOption(
      label: roster.nameOf(member),
      colour: roster.isMe(member) ? AreaColour.ink : AreaColour.occasions,
      selected: member.toLowerCase() == assigned.toLowerCase(),
      onTap: () => onChanged(member),
    ),
  FaceOption(
    label: 'Anyone',
    icon: Icons.groups_outlined,
    colour: AreaColour.admin,
    selected: assigned.isEmpty,
    onTap: () => onChanged(''),
  ),
];

/// Asks who's doing [task]. Returns the member, an empty name for anyone, or
/// null when it's closed without choosing.
Future<String?> pickAssignee(
  BuildContext context,
  HouseholdRoster roster, {
  required String task,
  required String assigned,
}) => showSheet<String>(
  context,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Who’s doing it?', style: pageHeading.copyWith(fontSize: 20)),
          const SizedBox(height: 4),
          Text(task, style: TextStyle(color: muted, fontSize: 13.5)),
          const SizedBox(height: 14),
          FacePicker(
            options: assigneeOptions(
              roster,
              assigned: assigned,
              onChanged: (member) => Navigator.pop(context, member),
            ),
          ),
        ],
      ),
    ),
  ),
);

/// Who's doing something, for its panel. Tapping it chooses someone else,
/// unless it's [done] or there's nobody to give it to.
ItemFact assigneeFact(
  HouseholdRoster roster, {
  required String assigned,
  required bool done,
  ItemRun? run,
}) => (
  label: 'Who’s doing it',
  value: assigned.isNotEmpty
      ? roster.nameOf(assigned)
      : roster.canAssign && !done
      ? 'Anyone'
      : '',
  run: roster.canAssign && !done ? run : null,
);

/// The initials of whoever is doing a task, or a group for "Anyone".
class AssigneeFace extends StatelessWidget {
  const AssigneeFace({
    super.key,
    required this.roster,
    required this.assigned,
    this.radius = 10,
  });

  final HouseholdRoster roster;
  final String assigned;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colour = assigned.isEmpty
        ? AreaColour.admin
        : roster.isMe(assigned)
        ? AreaColour.ink
        : AreaColour.occasions;
    return CircleAvatar(
      radius: radius,
      backgroundColor: colour.background,
      foregroundColor: colour.foreground,
      child: assigned.isEmpty
          ? Icon(Icons.groups_outlined, size: radius * 1.3)
          : Text(
              initialsOf(roster.nameOf(assigned)),
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: radius * 0.9,
                fontWeight: FontWeight.w800,
              ),
            ),
    );
  }
}

/// Who's doing a task: their initials and name, or "Anyone".
class AssigneeChip extends StatelessWidget {
  const AssigneeChip({
    super.key,
    required this.roster,
    required this.assigned,
    required this.task,
  });

  final HouseholdRoster roster;
  final String assigned;
  final String task;

  @override
  Widget build(BuildContext context) {
    final anyone = assigned.isEmpty;
    final name = anyone ? 'Anyone' : roster.nameOf(assigned);
    return Semantics(
      label: anyone ? 'Anyone can do $task' : '$name: $task',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AssigneeFace(roster: roster, assigned: assigned),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: anyone ? muted : ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
