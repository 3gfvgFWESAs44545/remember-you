import 'package:flutter/material.dart';

import '../../app/design.dart';
import '../../app/ry_icons.dart';

/// One of the smaller choices under "Something else".
typedef AddOption = ({String key, String label, Widget leading});

/// Asks "What are you adding?" with two big choices, a gift or a task, and
/// a short list of everything else underneath. Returns `gift`, `task` or the
/// [AddOption.key] that was picked, or null if the sheet was dismissed.
Future<String?> showAddChooser(
  BuildContext context, {
  String? forName,
  bool showTask = true,
  List<AddOption> others = const [],
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: paper,
  builder: (sheetContext) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: const Text(
                'What are you adding?',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
            ),
            if (forName != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'For $forName',
                  style: const TextStyle(color: muted, fontSize: 15),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _BigChoice(
                    label: 'A gift',
                    hint: 'An idea or something to buy',
                    leading: const RyIconTile('section-gifts', size: 48),
                    onTap: () => Navigator.pop(sheetContext, 'gift'),
                  ),
                ),
                if (showTask) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: _BigChoice(
                      label: 'A task',
                      hint: 'Something that needs doing',
                      leading: const AreaTile(
                        icon: Icons.checklist_rounded,
                        colour: AreaColour.ink,
                        size: 48,
                      ),
                      onTap: () => Navigator.pop(sheetContext, 'task'),
                    ),
                  ),
                ],
              ],
            ),
            if (others.isNotEmpty) ...[
              const SettingsLabel('Something else'),
              SettingsGroup(
                children: [
                  for (final option in others)
                    ListTile(
                      leading: option.leading,
                      title: Text(option.label),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.pop(sheetContext, option.key),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  ),
);

class _BigChoice extends StatelessWidget {
  const _BigChoice({
    required this.label,
    required this.hint,
    required this.leading,
    required this.onTap,
  });

  final String label;
  final String hint;
  final Widget leading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    hint: hint,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: porcelain,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: rule),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              leading,
              const SizedBox(height: 12),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(hint, style: const TextStyle(color: muted)),
            ],
          ),
        ),
      ),
    ),
  );
}
