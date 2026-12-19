import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../sync/household_code.dart';
import '../../sync/household_sync.dart';
import '../../sync/household_token_store.dart';
import 'household_code_qr.dart';
import 'household_setup_guide.dart';

class HouseholdInvitePage extends StatelessWidget {
  const HouseholdInvitePage({
    super.key,
    required this.repository,
    this.tokenStore,
    this.httpClient,
  });

  final String repository;
  final HouseholdTokenStore? tokenStore;
  final http.Client Function()? httpClient;

  Future<void> _invite(BuildContext context) async {
    final sent = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _InviteMemberDialog(repository: repository),
    );
    if (sent == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sent
              ? 'Invitation sent. Ask them to accept it on GitHub.'
              : 'This person already has repository access.',
        ),
      ),
    );
  }

  Uri _repositoryPage(List<String> suffix) => Uri(
    scheme: 'https',
    host: 'github.com',
    pathSegments: [...repository.split('/'), ...suffix],
  );

  Future<void> _copy(BuildContext context, {required bool instructions}) async {
    final text = instructions
        ? 'Join my household in Remember You\n\n'
              '1. Sign in to your own GitHub account and accept the invitation:\n'
              '${_repositoryPage(['invitations'])}\n\n'
              '2. Open Remember You. Tap Got a code in a message, or go to Settings → Personal mode → Open household. Paste the invitation link or enter this address:\n'
              '$repository\n\n'
              '3. Tap Join an existing household, then Sync now. Use your own GitHub access token. '
              'The app has instructions for creating one.'
        : repository;
    var message = instructions
        ? 'Joining instructions copied.'
        : 'Household address copied.';
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      message = 'Copy is unavailable. You can select the address above.';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Household invites')),
    body: LandscapeBackdrop(
      child: SizedBox.expand(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                22,
                22,
                22,
                28 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                CircleAvatar(
                  radius: 37,
                  backgroundColor: washFor(const Color(0xfff0e0f6)),
                  foregroundColor: accent,
                  child: Icon(Icons.person_add_alt_1_outlined, size: 38),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Invite a household member',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.8,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Give a family member or partner access to your shared plans and lists.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                _HouseholdCodeCard(
                  repository: repository,
                  tokens: tokenStore ?? HouseholdTokenStore.instance,
                  httpClient: httpClient,
                ),
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(17),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Or invite their GitHub account',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Invite their GitHub username with write access so '
                          'they can sync changes from their phone.',
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilledButton.icon(
                            onPressed: () => _invite(context),
                            icon: const Icon(Icons.person_add_alt_1_outlined),
                            label: const Text('Invite with GitHub username'),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => openHouseholdGitHub(
                              context,
                              _repositoryPage(['settings', 'access']),
                            ),
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 16,
                            ),
                            label: const Text('Open GitHub Collaborators'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(17),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          'Share the household address',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Ask them to accept the invitation on GitHub. On '
                          'their phone, tap Got a code in a message during '
                          'setup, paste the invitation link or this address, '
                          'and tap Join an existing household.',
                        ),
                        const SizedBox(height: 12),
                        SelectableText(
                          repository,
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _copy(context, instructions: true),
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: const Text('Copy joining instructions'),
                              ),
                              TextButton(
                                onPressed: () =>
                                    _copy(context, instructions: false),
                                child: const Text('Copy address only'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                ListTile(
                  contentPadding: EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(Icons.lock_outline_rounded, color: accent),
                  title: Text(
                    'Everyone with your household code shares your token. '
                    'Delete the token on GitHub to stop their access, then '
                    'send a new code to the people who should keep it.',
                    style: TextStyle(color: accent, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _InviteMemberDialog extends StatefulWidget {
  const _InviteMemberDialog({required this.repository});

  final String repository;

  @override
  State<_InviteMemberDialog> createState() => _InviteMemberDialogState();
}

class _InviteMemberDialogState extends State<_InviteMemberDialog> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _token = TextEditingController();
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _username.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || !_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final client = http.Client();
    try {
      final sent = await GitHubHouseholdSync(client: client).inviteMember(
        repository: widget.repository,
        token: _token.text,
        username: _username.text,
      );
      if (mounted) Navigator.pop(context, sent);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is HouseholdSyncException
              ? error.message
              : 'Could not confirm the invitation. Check GitHub Collaborators before trying again.';
          _sending = false;
        });
      }
    } finally {
      client.close();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_sending,
    child: AlertDialog(
      title: const Text('Invite a household member'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'This gives them write access to your private household '
              'repository. GitHub asks them to accept the invitation.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _username,
              enabled: !_sending,
              decoration: const InputDecoration(labelText: 'GitHub username'),
              autocorrect: false,
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Enter their GitHub username.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _token,
              enabled: !_sending,
              decoration: const InputDecoration(
                labelText: 'Your GitHub access token',
              ),
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Enter your GitHub access token.'
                  : null,
            ),
            const HouseholdTokenHelp(),
            if (_error case final error?)
              Semantics(liveRegion: true, child: Text(error)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _sending ? null : _send,
          child: Text(_sending ? 'Sending…' : 'Send invitation'),
        ),
      ],
    ),
  );
}

/// Shares a household code: the address and a token that only reaches this
/// repository, so someone can join without a GitHub account.
class _HouseholdCodeCard extends StatefulWidget {
  const _HouseholdCodeCard({
    required this.repository,
    required this.tokens,
    this.httpClient,
  });

  final String repository;
  final HouseholdTokenStore tokens;
  final http.Client Function()? httpClient;

  @override
  State<_HouseholdCodeCard> createState() => _HouseholdCodeCardState();
}

class _HouseholdCodeCardState extends State<_HouseholdCodeCard> {
  bool _working = false;

  /// The household code, asking for a repo-only token first if this phone
  /// doesn't have one. Null if the person cancels.
  Future<String?> _code() async {
    var token = await widget.tokens.read(widget.repository);
    if (token == null || !isRepositoryOnlyToken(token)) {
      if (!mounted) return null;
      token = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _CodeTokenDialog(
          repository: widget.repository,
          savedIsClassic: token != null,
          httpClient: widget.httpClient,
        ),
      );
      if (token == null) return null;
      await widget.tokens.write(widget.repository, token);
    }
    return encodeHouseholdCode(widget.repository, token);
  }

  Future<void> _showQr() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final code = await _code();
      if (code != null && mounted) await showHouseholdCodeQr(context, code);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _share() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final code = await _code();
      if (code == null) return;
      final message = householdCodeMessage(code);
      var note = 'Invite copied. Send it to them in a private message.';
      try {
        await Clipboard.setData(ClipboardData(text: message));
      } catch (_) {
        note = 'Copy is unavailable on this device.';
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(note)));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Share a household code',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'The easiest way in. They scan the QR code or paste the code into '
            'Remember You, pick a name and they’re in. No GitHub account '
            'needed.',
          ),
          const SizedBox(height: 6),
          Text(
            'The code holds a token that only reaches this household’s '
            'repository. Anyone with it can see and change your shared plans, '
            'so only send it to people in your household.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('show-household-qr'),
                onPressed: _working ? null : _showQr,
                icon: const Icon(Icons.qr_code_2_rounded),
                label: const Text('Show QR code'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('share-household-code'),
                onPressed: _working ? null : _share,
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copy household code'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Asks for a fine-grained token for this repository, and checks it opens
/// the repository before it goes into a code.
class _CodeTokenDialog extends StatefulWidget {
  const _CodeTokenDialog({
    required this.repository,
    required this.savedIsClassic,
    this.httpClient,
  });

  final String repository;
  final bool savedIsClassic;
  final http.Client Function()? httpClient;

  @override
  State<_CodeTokenDialog> createState() => _CodeTokenDialogState();
}

class _CodeTokenDialogState extends State<_CodeTokenDialog> {
  final _form = GlobalKey<FormState>();
  final _token = TextEditingController();
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_checking || !_form.currentState!.validate()) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    final client = widget.httpClient?.call() ?? http.Client();
    try {
      await GitHubHouseholdSync(
        client: client,
      ).checkAccess(repository: widget.repository, token: _token.text);
      if (mounted) Navigator.pop(context, _token.text.trim());
    } catch (error) {
      if (mounted) {
        setState(() {
          _checking = false;
          _error = error is HouseholdSyncException
              ? '${error.message} Make sure you picked ${widget.repository} '
                    'under Repository access.'
              : 'Could not reach GitHub. Try again.';
        });
      }
    } finally {
      client.close();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_checking,
    child: AlertDialog(
      title: const Text('Token for the household code'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.savedIsClassic
                  ? 'This phone has a classic token, which can reach all your '
                        'repositories, so it can’t go in a code. Make a '
                        'fine-grained token for just ${widget.repository}.'
                  : 'Paste a fine-grained token for just '
                        '${widget.repository}. It’s saved on this phone too.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey('code-token'),
              controller: _token,
              enabled: !_checking,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Fine-grained token',
                hintText: 'github_pat_…',
              ),
              validator: (value) => isRepositoryOnlyToken(value ?? '')
                  ? null
                  : 'Use a fine-grained token. It starts with github_pat_.',
            ),
            const HouseholdTokenHelp(),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Semantics(liveRegion: true, child: Text(error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _checking ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _checking ? null : _check,
          child: Text(_checking ? 'Checking…' : 'Use this token'),
        ),
      ],
    ),
  );
}
