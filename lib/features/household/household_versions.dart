import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/design.dart';
import '../../data/app_database.dart';
import '../../data/record_fields.dart';
import '../../log_error.dart';

/// Who in the household is on its data version, kept up to date as it syncs.
class HouseholdVersions extends StatefulWidget {
  const HouseholdVersions({super.key, required this.household});

  final AppDatabase household;

  @override
  State<HouseholdVersions> createState() => _HouseholdVersionsState();
}

class _HouseholdVersionsState extends State<HouseholdVersions> {
  List<HouseholdMemberStatus> _members = const [];
  StreamSubscription<void>? _syncs;

  @override
  void initState() {
    super.initState();
    _load();
    _syncs = widget.household.sharedUpdates.listen((_) => _load());
  }

  @override
  void dispose() {
    _syncs?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final members = await widget.household.loadMemberVersions();
      if (mounted) setState(() => _members = members);
    } catch (error, stack) {
      logError(error, stack);
      // The rest of the household settings work without them.
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_members.isNotEmpty) ...[
        SettingsGroup(
          children: [for (final member in _members) _MemberRow(member)],
        ),
        const SizedBox(height: 10),
      ],
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          _members.isEmpty
              ? 'Sync your household to see who’s on data version '
                    '$householdDataVersion.'
              : 'Your household is on data version $householdDataVersion. '
                    'Anyone on another version is locked out until they match.',
          style: TextStyle(color: muted, fontSize: 13, height: 1.45),
        ),
      ),
    ],
  );
}

/// A household member, with a tick when their app is on this data version.
class _MemberRow extends StatelessWidget {
  const _MemberRow(this.member);

  final HouseholdMemberStatus member;

  @override
  Widget build(BuildContext context) {
    // The household only opens when it's on this phone's version, so this
    // phone is always on the right one.
    final data = member.thisPhone ? householdDataVersion : member.version?.data;
    final app = member.version?.app ?? '';
    final (icon, colour, label, detail) = switch (data) {
      null => (
        Icons.schedule_rounded,
        muted,
        'Not checked yet',
        'Hasn’t opened the household on a new enough app yet',
      ),
      householdDataVersion => (
        Icons.check_circle_rounded,
        pine,
        'On the right version',
        'Data version $data',
      ),
      < householdDataVersion => (
        Icons.error_outline_rounded,
        coral,
        'Needs to update',
        'Data version $data · needs to update',
      ),
      _ => (
        Icons.hourglass_top_rounded,
        muted,
        'Ahead of the household',
        'Data version $data · waiting for the owner to update',
      ),
    };
    return ListTile(
      title: Text(
        [
          member.name,
          if (member.owner) 'owner',
          if (member.thisPhone) 'you',
        ].join(' · '),
      ),
      subtitle: Text([detail, if (app.isNotEmpty) 'app $app'].join(' · ')),
      trailing: Icon(icon, color: colour, semanticLabel: label),
    );
  }
}
