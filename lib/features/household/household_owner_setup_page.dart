import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../app/design.dart';
import '../../app/palette.dart';
import '../../sync/household_code.dart';
import '../../sync/household_sync.dart';
import '../../sync/household_token_store.dart';
import 'household_setup_guide.dart';

typedef StartedHousehold = ({String repository, String token});

/// Walks the person starting a household through GitHub one task at a time:
/// sign in, make a private repository, make a token for it, and paste it
/// back. The token and their name are saved on this phone. Returns the new
/// household, or null if they backed out.
Future<StartedHousehold?> startHousehold(
  BuildContext context, {
  HouseholdTokenStore? tokens,
  http.Client Function()? httpClient,
}) => Navigator.of(context).push<StartedHousehold>(
  MaterialPageRoute(
    builder: (_) => HouseholdOwnerSetupPage(
      tokens: tokens ?? HouseholdTokenStore.instance,
      httpClient: httpClient,
    ),
  ),
);

enum _Page { intro, signIn, repository, address, token, paste, done }

class HouseholdOwnerSetupPage extends StatefulWidget {
  const HouseholdOwnerSetupPage({
    super.key,
    required this.tokens,
    this.httpClient,
  });

  final HouseholdTokenStore tokens;
  final http.Client Function()? httpClient;

  @override
  State<HouseholdOwnerSetupPage> createState() =>
      _HouseholdOwnerSetupPageState();
}

class _HouseholdOwnerSetupPageState extends State<HouseholdOwnerSetupPage> {
  var _page = _Page.intro;
  final _addressForm = GlobalKey<FormState>();
  final _pasteForm = GlobalKey<FormState>();
  final _address = TextEditingController();
  final _token = TextEditingController();
  final _name = TextEditingController();
  final _scroll = ScrollController(keepScrollOffset: false);
  String? _repository;
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _address.dispose();
    _token.dispose();
    _name.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _go(_Page page) => setState(() {
    _page = page;
    _error = null;
  });

  void _back() {
    if (_checking) return;
    if (_page == _Page.intro || _page == _Page.done) {
      Navigator.pop(context);
    } else {
      _go(_Page.values[_page.index - 1]);
    }
  }

  Future<void> _next() async {
    switch (_page) {
      case _Page.address:
        if (!_addressForm.currentState!.validate()) return;
        _repository = GitHubHouseholdSync.repositoryFromAddress(_address.text);
        _go(_Page.token);
      case _Page.paste:
        await _check();
      case _Page.done:
        Navigator.pop(context, (
          repository: _repository!,
          token: _token.text.trim(),
        ));
      default:
        _go(_Page.values[_page.index + 1]);
    }
  }

  Future<void> _check() async {
    if (_checking || !_pasteForm.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _checking = true;
      _error = null;
    });
    final repository = _repository!;
    final token = _token.text.trim();
    final client = widget.httpClient?.call() ?? http.Client();
    try {
      await GitHubHouseholdSync(
        client: client,
      ).checkAccess(repository: repository, token: token);
      await widget.tokens.write(repository, token);
      await widget.tokens.writeMemberName(repository, _name.text.trim());
      await widget.tokens.writeOwner(repository);
      if (mounted) {
        setState(() => _checking = false);
        _go(_Page.done);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _checking = false;
          _error = switch (error) {
            HouseholdSyncException(accessDenied: true) =>
              'GitHub didn’t let this token open $repository. Go back a step '
                  'and check that you chose Only select repositories and '
                  'picked $repository, and that Contents says Read and write. '
                  'Also check the address on the previous page.',
            HouseholdSyncException(:final message) => message,
            _ => 'Could not reach GitHub. Check your connection and try again.',
          };
        });
      }
    } finally {
      client.close();
    }
  }

  Future<void> _pasteToken() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text != null && text.isNotEmpty) _token.text = text;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _page == _Page.intro,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _back();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: _checking ? null : _back,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: _progress(),
        centerTitle: true,
      ),
      body: LandscapeBackdrop(
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey(_page),
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _content(),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: CoralButton(
                    key: const ValueKey('owner-next'),
                    label: switch (_page) {
                      _Page.intro => 'Let’s start',
                      _Page.signIn => 'I’m signed in',
                      _Page.repository => 'I’ve made it',
                      _Page.token => 'I’ve copied it',
                      _Page.paste => _checking ? 'Checking…' : 'Check and save',
                      _Page.done => 'Continue',
                      _ => 'Next',
                    },
                    onPressed: _checking ? null : _next,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _progress() {
    final count = _Page.values.length;
    return Semantics(
      label: 'Step ${_page.index + 1} of $count',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var dot = 0; dot < count; dot++)
            Container(
              width: dot == _page.index ? 18 : 7,
              height: 7,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: dot <= _page.index
                    ? coral
                    : washFor(const Color(0xffe7b8c3)),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _content() => switch (_page) {
    _Page.intro => [
      _icon(Icons.home_work_outlined),
      _heading(
        'Start a household',
        'Share plans, gifts and lists with someone close, each on your own '
            'phone.',
      ),
      _card([
        const Text(
          'How it works',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Your household’s shared data is kept in a private space on GitHub, '
          'a free website for storing files. Only you, and the people you '
          'invite, can see it.',
        ),
      ]),
      _card([
        const Text(
          'What you’ll do',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        _bullet('1', 'Sign in to GitHub, or make a free account.'),
        _bullet(
          '2',
          'Make a private repository. That’s GitHub’s name for a '
              'folder.',
        ),
        _bullet(
          '3',
          'Make a key, called a token, that only opens that '
              'repository.',
        ),
        _bullet('4', 'Paste the token here.'),
        const SizedBox(height: 4),
        Text(
          'One thing per screen. It takes about five minutes, and you only do '
          'it once. Your partner won’t need GitHub at all.',
          style: TextStyle(color: muted),
        ),
      ]),
    ],
    _Page.signIn => [
      _icon(Icons.login_rounded),
      _heading(
        'Sign in to GitHub',
        'Use the GitHub website in your browser. You don’t need the GitHub '
            'app.',
      ),
      _card([
        const Text('Already have an account? Sign in, then come back here.'),
        const SizedBox(height: 8),
        _linkButton(
          'Open GitHub sign-in',
          Uri.https('github.com', '/login'),
          filled: true,
        ),
        const Divider(height: 28),
        const Text(
          'New to GitHub? Sign up with your email. It’s free, and you can pick '
          'any username.',
        ),
        const SizedBox(height: 8),
        _linkButton('Make a free account', Uri.https('github.com', '/signup')),
      ]),
    ],
    _Page.repository => [
      _icon(Icons.folder_special_outlined),
      _heading(
        'Make a private repository',
        'This is where your household’s shared plans are saved.',
      ),
      _card([
        _bullet(
          '1',
          'Tap the button. GitHub opens with the name '
              'remember-you-household filled in and Private chosen.',
        ),
        _linkButton(
          'Open GitHub’s new repository page',
          newHouseholdRepositoryLink,
          filled: true,
        ),
        const SizedBox(height: 10),
        _bullet('2', 'Check that Private is chosen, not Public.'),
        _bullet(
          '3',
          'Further down, turn on Add README. On some screens it’s a tick '
              'box called Add a README file.',
        ),
        _bullet('4', 'Tap Create repository at the bottom.'),
      ]),
      _warning(
        'Don’t skip Add README',
        'GitHub can’t save anything into a completely empty repository, so '
            'the app can’t sync until it has a README. If you forget, the app '
            'will try to add one for you, or tell you how.',
      ),
    ],
    _Page.address => [
      _icon(Icons.link_rounded),
      _heading(
        'What’s its address?',
        'At the top of your new repository’s page, GitHub shows your username '
            'and the repository name.',
      ),
      _card([
        const Text(
          'Type it as username/repository-name, or copy the page’s link from '
          'your browser and paste it.',
        ),
        const SizedBox(height: 12),
        Form(
          key: _addressForm,
          child: TextFormField(
            key: const ValueKey('owner-address'),
            controller: _address,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Repository address',
              hintText: 'your-name/remember-you-household',
              prefixIcon: Icon(Icons.lock_outline_rounded),
            ),
            onFieldSubmitted: (_) => _next(),
            validator: (value) =>
                GitHubHouseholdSync.repositoryFromAddress(value ?? '') == null
                ? 'Enter it like your-name/remember-you-household.'
                : null,
          ),
        ),
      ]),
    ],
    _Page.token => [
      _icon(Icons.key_rounded),
      _heading(
        'Make a token for it',
        'A token is like a key. This one only opens ${_repository ?? 'your '
                'household repository'}, nothing else in your account.',
      ),
      _card([
        _bullet(
          '1',
          'Tap the button. GitHub’s token form opens with the name, a '
              'one-year expiry and the permission it needs already filled in.',
        ),
        _linkButton(
          'Open GitHub’s token form',
          householdTokenLink,
          filled: true,
        ),
        const SizedBox(height: 10),
        _bullet(
          '2',
          'Under Repository access, choose Only select repositories, then '
              'pick ${_repository?.split('/').last ?? 'your household '
                      'repository'} from the list.',
        ),
        _bullet(
          '3',
          'Under Permissions, check that Contents says Read and write. Leave '
              'everything else as it is.',
        ),
        _bullet(
          '4',
          'Tap Generate token at the bottom, then Generate token again to '
              'confirm.',
        ),
        _bullet(
          '5',
          'Tap the copy button next to the token. It starts with github_pat_.',
        ),
      ]),
      _warning(
        'GitHub only shows the token once',
        'Copy it before you leave that page. If you lose it, just make '
            'another one.',
      ),
    ],
    _Page.paste => [
      _icon(Icons.content_paste_rounded),
      _heading(
        'Paste your token',
        'The app checks it opens your repository, then saves it encrypted on '
            'this phone. You won’t be asked for it again.',
      ),
      _card([
        Form(
          key: _pasteForm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const ValueKey('owner-token'),
                controller: _token,
                enabled: !_checking,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Token',
                  hintText: 'github_pat_…',
                  suffixIcon: IconButton(
                    tooltip: 'Paste',
                    onPressed: _checking ? null : _pasteToken,
                    icon: const Icon(Icons.content_paste_rounded),
                  ),
                ),
                validator: (value) => isRepositoryOnlyToken(value ?? '')
                    ? null
                    : 'Paste the token that starts with github_pat_.',
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const ValueKey('owner-name'),
                controller: _name,
                enabled: !_checking,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Your name',
                  helperText: 'What your household will see, such as on tasks.',
                ),
                onFieldSubmitted: (_) => _next(),
                validator: (value) {
                  final name = (value ?? '').trim();
                  if (name.isEmpty) return 'Enter your name.';
                  if (name.length > 40) return 'Use 40 characters or fewer.';
                  return null;
                },
              ),
            ],
          ),
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 14),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              key: const ValueKey('owner-error'),
              style: TextStyle(color: coral, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ]),
    ],
    _Page.done => [
      _icon(Icons.check_circle_outline_rounded),
      _heading('Your household is ready', 'It’s connected to $_repository.'),
      _card([
        const Text(
          'Inviting your partner',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Once you’re in, go to Settings → Household → Invite a household '
          'member and tap Show QR code. They install Remember You, tap '
          'Get started, then Scan their household code. That’s all they need '
          'to do.',
        ),
      ]),
    ],
  };

  Widget _icon(IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Icon(icon, size: 54, color: coral),
  );

  Widget _heading(String title, String subtitle) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.15,
            letterSpacing: -.6,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, height: 1.45),
        ),
      ],
    ),
  );

  Widget _card(List<Widget> children) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );

  Widget _bullet(String number, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: washFor(const Color(0xffffe1e8)),
          foregroundColor: coral,
          child: Text(
            number,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(height: 1.4))),
      ],
    ),
  );

  Widget _linkButton(String label, Uri link, {bool filled = false}) {
    final icon = const Icon(Icons.open_in_new_rounded, size: 18);
    void open() => openHouseholdGitHub(context, link);
    return Align(
      alignment: Alignment.centerLeft,
      child: filled
          ? FilledButton.icon(onPressed: open, icon: icon, label: Text(label))
          : OutlinedButton.icon(
              onPressed: open,
              icon: icon,
              label: Text(label),
            ),
    );
  }

  Widget _warning(String title, String text) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    color: washFor(const Color(0xffffe9d6)),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.priority_high_rounded, color: coral),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(text),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
