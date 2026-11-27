import 'package:flutter/material.dart';

import '../data/extra_tools.dart';

class ExtraToolsChoices extends StatelessWidget {
  const ExtraToolsChoices({
    super.key,
    required this.tools,
    required this.onChanged,
  });

  final ExtraTools tools;
  final ValueChanged<ExtraTools>? onChanged;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      CheckboxListTile(
        secondary: const Icon(Icons.shopping_basket_outlined),
        title: const Text('Shopping List'),
        subtitle: const Text('Aisles and reusable items'),
        value: tools.shopping,
        onChanged: onChanged == null
            ? null
            : (value) {
                onChanged!((
                  shopping: value == true,
                  lifeAdmin: tools.lifeAdmin,
                ));
              },
      ),
      CheckboxListTile(
        secondary: const Icon(Icons.event_repeat_outlined),
        title: const Text('Life Admin'),
        subtitle: const Text('Renewals and reminders'),
        value: tools.lifeAdmin,
        onChanged: onChanged == null
            ? null
            : (value) {
                onChanged!((
                  shopping: tools.shopping,
                  lifeAdmin: value == true,
                ));
              },
      ),
    ],
  );
}
