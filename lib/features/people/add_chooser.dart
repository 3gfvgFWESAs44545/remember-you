import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../app/ry_icons.dart';

/// One of the smaller choices under "Something else".
typedef AddOption = ({String key, String label, Widget leading});

/// Asks "What are you adding?". Everything else is listed first, and the two
/// big choices, a gift or a task, sit at the bottom where a thumb reaches
/// them. [primary] is the thing the current screen holds, such as an
/// occasion, shown as a wide button at the very bottom. Returns `gift`,
/// `task` or the [AddOption.key] that was picked, or null if dismissed.
Future<String?> showAddChooser(
  BuildContext context, {
  String? forName,
  bool showTask = true,
  AddOption? primary,
  List<AddOption> others = const [],
}) => showModalBottomSheet<String>(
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
                style: TextStyle(color: muted, fontSize: 15),
              ),
            ),
          if (others.isNotEmpty) ...[
            const SettingsLabel('Something else'),
            // Only this list scrolls, so the big choices stay in reach.
            Flexible(
              child: SingleChildScrollView(
                child: SettingsGroup(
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
              ),
            ),
          ],
          const SizedBox(height: 18),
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
          if (primary != null) ...[
            const SizedBox(height: 12),
            _PrimaryChoice(
              option: primary,
              onTap: () => Navigator.pop(sheetContext, primary.key),
            ),
          ],
        ],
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
        side: BorderSide(color: rule),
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
              Text(hint, style: TextStyle(color: muted)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PrimaryChoice extends StatelessWidget {
  const _PrimaryChoice({required this.option, required this.onTap});

  final AddOption option;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: option.label,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      // Deep green in every theme, so the white label stays readable.
      color: const Color(0xff21786a),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              option.leading,
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  option.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Icon(Icons.add_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    ),
  );
}
