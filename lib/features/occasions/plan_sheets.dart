import 'package:material_ui/material_ui.dart';

import '../../app/item_sheet.dart';
import '../../data/occasion_plans.dart';

/// Opens the panel for one task on a plan, or one step before a renewal.
Future<void> openPlanTask(
  BuildContext context,
  OccasionTask task, {

  /// Where it belongs, such as "Christmas".
  required String plan,
  List<ItemFact> facts = const [],
  required ItemRun onTick,
  required ItemRun onEdit,
  required ItemRun onDelete,
}) => showItemSheet(
  context,
  title: task.title,
  detail: plan,
  facts: facts,
  menu: ItemMenu(
    edit: onEdit,
    delete: () async {
      final confirmed = await confirmDelete(
        context,
        title: 'Delete ${task.title}?',
      );
      if (confirmed) await onDelete();
    },
  ),
  main: (
    label: task.done ? 'Put it back' : 'Tick off',
    icon: task.done ? Icons.undo_rounded : Icons.check_rounded,
    run: onTick,
  ),
);
