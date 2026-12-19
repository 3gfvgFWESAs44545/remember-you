import 'package:material_ui/material_ui.dart';

import '../../sync/household_code.dart';
import '../../sync/household_sync.dart';
import '../../sync/household_token_store.dart';

/// The household address in [text]: a household code, an owner/name address
/// or a GitHub link.
String? householdRepositoryFrom(String text) =>
    decodeHouseholdCode(text)?.repository ??
    GitHubHouseholdSync.repositoryFromAddress(text);

/// When [text] holds a household code, asks what to call this person, then
/// saves the code's token and their name on this phone. Returns the household
/// address, or null if they cancelled. Text without a code returns its
/// address unchanged.
Future<String?> joinFromHouseholdText(
  BuildContext context,
  String text, {
  HouseholdTokenStore? tokens,
}) async {
  final code = decodeHouseholdCode(text);
  if (code == null) return GitHubHouseholdSync.repositoryFromAddress(text);
  final store = tokens ?? HouseholdTokenStore.instance;
  final current = await store.readMemberName(code.repository);
  if (!context.mounted) return null;
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _MemberNameDialog(current: current),
  );
  if (name == null) return null;
  await store.write(code.repository, code.token);
  await store.writeMemberName(code.repository, name);
  return code.repository;
}

class _MemberNameDialog extends StatefulWidget {
  const _MemberNameDialog({this.current});

  final String? current;

  @override
  State<_MemberNameDialog> createState() => _MemberNameDialogState();
}

class _MemberNameDialogState extends State<_MemberNameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _name.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Welcome to the household'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'What should everyone call you? It shows when tasks are '
            'assigned to you.',
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('member-name'),
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Your name'),
            onFieldSubmitted: (_) => _done(),
            validator: (value) {
              final name = (value ?? '').trim();
              if (name.isEmpty) return 'Enter your name.';
              if (name.length > 40) return 'Use 40 characters or fewer.';
              return null;
            },
          ),
          const SizedBox(height: 12),
          const Text(
            'Your household code is saved encrypted on this phone, so you '
            'won’t be asked for it again.',
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _done, child: const Text('Join')),
    ],
  );
}
