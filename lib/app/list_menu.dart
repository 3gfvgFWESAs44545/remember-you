import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'painted_tile.dart';

/// The one round ⋯ button in a list's header. It fills in while the list is
/// only showing some of what's on it.
class ListMenuButton extends StatelessWidget {
  const ListMenuButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.narrowed = false,
  });

  /// Such as "Shopping options".
  final String label;
  final VoidCallback? onPressed;
  final bool narrowed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: narrowed ? ink : porcelain,
      foregroundColor: narrowed ? paper : ink,
      fixedSize: const Size.square(44),
      side: BorderSide(color: narrowed ? ink : rule),
    ),
    icon: const Icon(Icons.more_horiz_rounded, size: 22),
  );
}

/// One row of a list's ⋯ menu.
typedef ListMenuAction = ({
  /// A painted icon.
  String art,
  String label,
  String detail,
  Future<void> Function() run,
});

/// Shows a list's options and does what's picked.
Future<void> showListMenu(
  BuildContext context, {
  required String title,
  required List<ListMenuAction> actions,
}) async {
  final picked = await showModalBottomSheet<ListMenuAction>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: paper,
    builder: (context) => ListSheet(
      title: title,
      child: SettingsGroup(
        children: [
          for (final action in actions)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 3,
              ),
              leading: PaintedTile(action.art, size: 42),
              title: Text(action.label),
              subtitle: Text(action.detail),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.pop(context, action),
            ),
        ],
      ),
    ),
  );
  if (picked != null && context.mounted) await picked.run();
}

/// A choice in [pickFromList].
typedef ListChoice<T> = ({T value, String label, String detail});

/// Asks for one of a few choices. Null when it's dismissed, so [T] can be
/// nullable itself.
Future<({T value})?> pickFromList<T>(
  BuildContext context, {
  required String title,
  String detail = '',
  required T selected,
  required List<ListChoice<T>> choices,
}) => showModalBottomSheet<({T value})>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: paper,
  builder: (context) => ListSheet(
    title: title,
    detail: detail,
    child: SettingsGroup(
      children: [
        for (final choice in choices)
          Semantics(
            inMutuallyExclusiveGroup: true,
            checked: choice.value == selected,
            child: ListTile(
              tileColor: choice.value == selected ? accentSoft : null,
              leading: Icon(
                choice.value == selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: choice.value == selected ? accent : null,
              ),
              title: Text(choice.label),
              subtitle: choice.detail.isEmpty ? null : Text(choice.detail),
              onTap: () => Navigator.pop(context, (value: choice.value)),
            ),
          ),
      ],
    ),
  ),
);

/// The layout of a sheet about a list: a title, something that scrolls, and
/// buttons that stay in reach.
class ListSheet extends StatelessWidget {
  const ListSheet({
    super.key,
    required this.title,
    this.detail = '',
    required this.child,
    this.footer,
  });

  final String title;
  final String detail;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 680,
          maxHeight: MediaQuery.sizeOf(context).height * .82,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (detail.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(detail, style: TextStyle(color: muted)),
                ),
              const SizedBox(height: 14),
              Flexible(child: SingleChildScrollView(child: child)),
              if (footer != null) ...[const SizedBox(height: 14), footer!],
            ],
          ),
        ),
      ),
    ),
  );
}
