import 'package:material_ui/material_ui.dart';

import 'design.dart';

/// A round Filter button for a page's header, such as Occasions'.
class ListFilterButton<T> extends StatelessWidget {
  const ListFilterButton({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  // The first option is the default view.
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final filtered = value != options.keys.first;
    return Semantics(
      value: options[value],
      child: PopupMenuButton<MapEntry<T, String>>(
        tooltip: 'Filter',
        position: PopupMenuPosition.under,
        offset: const Offset(0, 4),
        padding: EdgeInsets.zero,
        color: porcelain,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          side: BorderSide(color: rule),
        ),
        // Matches the header's round gear button, and fills in while a
        // filter is on.
        style: IconButton.styleFrom(
          backgroundColor: filtered ? ink : porcelain,
          foregroundColor: filtered ? warmWhite : ink,
          fixedSize: const Size.square(44),
          shape: const CircleBorder(),
          side: BorderSide(color: filtered ? ink : rule),
        ),
        icon: const Icon(Icons.filter_list_rounded, size: 20),
        itemBuilder: (_) => [
          for (final option in options.entries)
            CheckedPopupMenuItem(
              value: option,
              checked: option.key == value,
              child: Text(option.value),
            ),
        ],
        onSelected: (option) => onChanged(option.key),
      ),
    );
  }
}
