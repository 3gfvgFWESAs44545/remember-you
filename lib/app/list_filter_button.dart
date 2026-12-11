import 'package:flutter/material.dart';

import 'design.dart';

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
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
          side: BorderSide(color: rule),
        ),
        style: IconButton.styleFrom(
          backgroundColor: filtered
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.primaryContainer,
          foregroundColor: filtered ? warmWhite : pine,
          fixedSize: const Size.square(40),
          shape: const CircleBorder(),
        ),
        icon: const Icon(Icons.filter_list_rounded, size: 22),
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
