import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../sync/household_sync.dart';

class HouseholdMembersPage extends StatefulWidget {
  const HouseholdMembersPage({
    super.key,
    required this.repository,
    this.loadMembers,
  });

  final String repository;
  final Future<List<HouseholdMember>> Function(String token)? loadMembers;

  @override
  State<HouseholdMembersPage> createState() => _HouseholdMembersPageState();
}

class _HouseholdMembersPageState extends State<HouseholdMembersPage> {
  final _token = TextEditingController();
  var _loading = false;
  String? _error;
  List<HouseholdMember>? _members;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<List<HouseholdMember>> _fetch(String token) async {
    final client = http.Client();
    try {
      return await GitHubHouseholdSync(
        client: client,
      ).listMembers(repository: widget.repository, token: token);
    } finally {
      client.close();
    }
  }

  Future<void> _load() async {
    if (_loading) return;
    final token = _token.text.trim();
    if (token.isEmpty) {
      setState(() => _error = 'Enter a GitHub access token.');
      return;
    }
    _token.clear();
    setState(() {
      _loading = true;
      _error = null;
      _members = null;
    });
    try {
      final members = await (widget.loadMembers ?? _fetch)(token);
      if (mounted) setState(() => _members = members);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is HouseholdSyncException
              ? error.message
              : 'Could not read the member list.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = _members;
    return Scaffold(
      appBar: AppBar(title: const Text('Household members')),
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
                  32 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  CircleAvatar(
                    radius: 37,
                    backgroundColor: washFor(const Color(0xfff0e0f6)),
                    foregroundColor: accent,
                    child: Icon(Icons.groups_outlined, size: 38),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    members == null
                        ? 'Household members'
                        : 'Members (${members.length})',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(widget.repository, textAlign: TextAlign.center),
                  const SizedBox(height: 22),
                  if (members != null && members.isEmpty)
                    const ListTile(
                      title: Text('GitHub returned no collaborators.'),
                    ),
                  for (final member in members ?? const <HouseholdMember>[])
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: washFor(const Color(0xfff0e0f6)),
                          foregroundColor: accent,
                          child: Text(
                            member.login.characters.first.toUpperCase(),
                          ),
                        ),
                        title: Text(member.login),
                        subtitle: member.role == null
                            ? null
                            : Text(member.role!),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Look up who has access to this repository. The token is used for this lookup.',
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _token,
                            obscureText: true,
                            autocorrect: false,
                            enableSuggestions: false,
                            enabled: !_loading,
                            onSubmitted: (_) => _load(),
                            decoration: const InputDecoration(
                              labelText: 'GitHub access token',
                            ),
                          ),
                          if (_error case final String error) ...[
                            const SizedBox(height: 10),
                            Text(
                              error,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _loading ? null : _load,
                            child: Text(_loading ? 'Loading…' : 'Load members'),
                          ),
                        ],
                      ),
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
}
