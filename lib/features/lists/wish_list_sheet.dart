import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import '../../log_error.dart';
import 'wish_editor.dart';

/// Points to a household member's Wish List while there's still a present to
/// buy them. [wishes] mustn't be empty.
class WishListCard extends StatelessWidget {
  const WishListCard({
    super.key,
    required this.name,
    required this.wishes,
    required this.onTap,
  });

  final String name;
  final List<HouseholdRecord> wishes;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final titles = [for (final wish in wishes) wish.fields['title'] ?? ''];
    final more = titles.length - 2;
    return Card(
      color: accentSoft,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: AreaTile(
          icon: Icons.redeem_outlined,
          size: 36,
          colour: AreaColour.birthdays,
        ),
        title: Text(
          'Check out $name’s Wish List',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          [titles.take(2).join(', '), if (more > 0) 'and $more more'].join(' '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

/// Shows what [person], a household member, would like, to add to the gifts on
/// one plan. [plan] holds the fields that put a gift on it, and [occasion]
/// says what it's for, such as "Christmas".
Future<void> showWishListSheet(
  BuildContext context,
  AppDatabase database, {
  required HouseholdRecord person,
  required String occasion,
  required Map<String, String> plan,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: paper,
  builder: (_) => _WishListSheet(
    database: database,
    person: person,
    occasion: occasion,
    plan: plan,
  ),
);

class _WishListSheet extends StatefulWidget {
  const _WishListSheet({
    required this.database,
    required this.person,
    required this.occasion,
    required this.plan,
  });

  final AppDatabase database;
  final HouseholdRecord person;
  final String occasion;
  final Map<String, String> plan;

  @override
  State<_WishListSheet> createState() => _WishListSheetState();
}

class _WishListSheetState extends State<_WishListSheet> {
  late var _data = _load();
  bool _saving = false;
  bool _failed = false;

  Future<({List<HouseholdRecord> wishes, List<HouseholdRecord> gifts})>
  _load() async => (
    wishes: await widget.database.loadWishesOf(widget.person),
    gifts: [
      for (final gift in await widget.database.loadRecords(RecordKind.gifts))
        // An idea that isn't for anything yet can still go on this plan.
        if (gift.fields['personId'] == '${widget.person.id}' &&
            !isLooseGiftIdea(gift))
          gift,
    ],
  );

  Future<void> _plan(HouseholdRecord wish) async {
    if (_saving) return;
    setState(() => _saving = true);
    var failed = false;
    try {
      await widget.database.planWish(widget.person, wish, plan: widget.plan);
    } catch (error, stack) {
      logError(error, stack);
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failed = failed;
      _data = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final name = (widget.person.fields['title'] ?? '').trim().split(' ').first;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$name’s Wish List',
              style: pageHeading.copyWith(fontSize: 22),
            ),
            const SizedBox(height: 4),
            Text(
              _failed
                  ? 'Could not add the gift. Try again.'
                  : 'Tap + to add one to your ${widget.occasion} gifts. '
                        '$name won’t know.',
              style: TextStyle(color: _failed ? coral : muted),
            ),
            const SizedBox(height: 14),
            FutureBuilder(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return OutlinedButton(
                    onPressed: () => setState(() {
                      _data = _load();
                    }),
                    child: const Text('Could not load the list. Retry'),
                  );
                }
                final data = snapshot.data;
                if (data == null) return const LinearProgressIndicator();
                return WishGroup(
                  wishes: data.wishes,
                  gifts: data.gifts,
                  name: name,
                  onPlan: _saving ? null : _plan,
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
