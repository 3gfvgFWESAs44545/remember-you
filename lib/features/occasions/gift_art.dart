import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';

/// The painted icon for how far along a gift is: a light bulb for an idea, a
/// bag once it's one to buy, and a wrapped present when it's bought.
String giftArt(HouseholdRecord gift) => switch (gift.fields['status']) {
  'Bought' || 'Given' => const [
    'present-red',
    'present-green',
    'present-blue',
  ][gift.id % 3],
  'To buy' => 'gift-to-buy',
  _ => 'gift-idea',
};

/// Where a gift is up to, in the colour of its icon.
class GiftStatusLabel extends StatelessWidget {
  const GiftStatusLabel(this.gift, {super.key});

  final HouseholdRecord gift;

  @override
  Widget build(BuildContext context) {
    final status = gift.fields['status'] ?? '';
    return Text(
      status.isEmpty ? 'Idea' : status,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: switch (status) {
          'Bought' || 'Given' => AreaColour.lists.foreground,
          'To buy' => AreaColour.ink.foreground,
          _ => AreaColour.admin.foreground,
        },
      ),
    );
  }
}
