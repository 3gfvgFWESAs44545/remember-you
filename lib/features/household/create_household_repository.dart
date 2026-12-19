import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../../sync/household_sync.dart';
import 'household_setup_guide.dart';

typedef CreatedHousehold = ({String repository, String? firstSyncToken});

Future<CreatedHousehold?> createHouseholdRepository(
  BuildContext context, {
  bool offerFirstSync = false,
}) => showDialog<CreatedHousehold>(
  context: context,
  barrierDismissible: false,
  builder: (_) =>
      _CreateHouseholdRepositoryDialog(offerFirstSync: offerFirstSync),
);

class _CreateHouseholdRepositoryDialog extends StatefulWidget {
  const _CreateHouseholdRepositoryDialog({required this.offerFirstSync});

  final bool offerFirstSync;

  @override
  State<_CreateHouseholdRepositoryDialog> createState() =>
      _CreateHouseholdRepositoryDialogState();
}

class _CreateHouseholdRepositoryDialogState
    extends State<_CreateHouseholdRepositoryDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _token = TextEditingController();
  String? _error;
  bool _creating = false;
  bool _useForFirstSync = true;

  @override
  void dispose() {
    _name.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_creating || !_form.currentState!.validate()) return;
    setState(() {
      _creating = true;
      _error = null;
    });
    final client = http.Client();
    try {
      final repository = await GitHubHouseholdSync(
        client: client,
      ).createPrivateRepository(name: _name.text, token: _token.text);
      if (mounted) {
        Navigator.pop(context, (
          repository: repository,
          firstSyncToken: widget.offerFirstSync && _useForFirstSync
              ? _token.text.trim()
              : null,
        ));
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _creating = false;
          _error = error is HouseholdSyncException
              ? error.message
              : 'Could not confirm creation. Check your repositories on GitHub before trying again.';
        });
      }
    } finally {
      client.close();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_creating,
    child: AlertDialog(
      title: const Text('Create private data repository'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Create a private repository on your GitHub account. The access token is used for this request.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              enabled: !_creating,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Repository name',
                hintText: 'remember-you-household',
              ),
              validator: (value) =>
                  GitHubHouseholdSync.validNewRepositoryName(value ?? '')
                  ? null
                  : 'Enter a separate repository name.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _token,
              enabled: !_creating,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'GitHub access token',
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Enter an access token.'
                  : null,
            ),
            const HouseholdTokenHelp(creatingRepository: true),
            if (widget.offerFirstSync)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Use this token for the first sync'),
                subtitle: const Text('Held in memory until setup finishes.'),
                value: _useForFirstSync,
                onChanged: _creating
                    ? null
                    : (value) =>
                          setState(() => _useForFirstSync = value ?? false),
              ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Semantics(liveRegion: true, child: Text(error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _creating ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _creating ? null : _create,
          child: Text(_creating ? 'Creating…' : 'Create private repository'),
        ),
      ],
    ),
  );
}
