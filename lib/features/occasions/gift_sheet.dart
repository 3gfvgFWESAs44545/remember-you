import 'package:material_ui/material_ui.dart';

import '../../app/item_sheet.dart';
import '../../app/web_link.dart';
import '../../data/app_database.dart';
import '../../data/occasion_plans.dart';

/// Opens a gift's panel, the same one from Gift ideas, a person's page, a plan
/// and History.
Future<void> openGift(
  BuildContext context,
  HouseholdRecord gift, {

  /// Who it's for now, when their name has changed since it was saved.
  String? recipient,

  /// Marks it as bought, or puts it back to buy.
  required ItemRun onTick,
  ItemRun? onEdit,
  required ItemRun onDelete,
}) {
  final fields = gift.fields;
  final title = fields['title'] ?? '';
  final outstanding = isGiftOutstanding(gift);
  final link = webLink(fields['link']);
  Future<void> open() => openWebLink(context, link!);
  return showItemSheet(
    context,
    title: title,
    detail: outstanding ? 'Gift idea' : 'Gift',
    facts: [
      (
        label: 'Who it’s for',
        value: recipient ?? fields['person'] ?? '',
        run: null,
      ),
      (label: 'Occasion', value: fields['occasion'] ?? '', run: null),
      (
        label: 'Status',
        value: switch (fields['status']) {
          null || '' => 'Idea',
          final status => status,
        },
        run: null,
      ),
      (label: 'Budget or price', value: fields['cost'] ?? '', run: null),
      (label: 'Shop', value: fields['shop'] ?? '', run: null),
      (
        label: 'Link',
        value: fields['link'] ?? '',
        run: link == null ? null : open,
      ),
      (
        label: 'Who can see it',
        value: fields['visibility'] == 'Household'
            ? 'Your household'
            : 'Only you',
        run: null,
      ),
      (label: 'Notes', value: fields['notes'] ?? '', run: null),
    ],
    menu: ItemMenu(
      edit: onEdit,
      delete: () async {
        if (await confirmDelete(context, title: 'Delete $title?')) {
          await onDelete();
        }
      },
    ),
    main: outstanding
        ? (label: 'Mark as bought', icon: Icons.check_rounded, run: onTick)
        // One that's been given is done with.
        : fields['status'] == 'Given'
        ? link == null
              ? null
              : (
                  label: 'Open the link',
                  icon: Icons.open_in_new_rounded,
                  run: open,
                )
        : (label: 'Put it back to buy', icon: Icons.undo_rounded, run: onTick),
  );
}
