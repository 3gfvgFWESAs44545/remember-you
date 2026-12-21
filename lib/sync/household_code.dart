import 'dart:convert';

import 'household_sync.dart';

/// A household code lets someone join without a GitHub account of their own.
/// It holds the household address and a fine-grained token that only reaches
/// that repository, so anyone with the code can see and change the shared
/// household data until the token is deleted on GitHub.
typedef HouseholdCode = ({String repository, String token});

const householdCodePrefix = 'remember-you-household:';

/// Whether [token] is a fine-grained token, which is limited to the
/// repositories and permissions chosen on GitHub. Classic tokens reach every
/// repository the account can, so they're never put in a household code.
bool isRepositoryOnlyToken(String token) =>
    token.trim().startsWith('github_pat_');

String encodeHouseholdCode(String repository, String token) =>
    householdCodePrefix +
    base64Url
        .encode(
          utf8.encode(
            jsonEncode({
              'v': 1,
              'r': repository.trim().toLowerCase(),
              't': token.trim(),
            }),
          ),
        )
        .replaceAll('=', '');

/// Finds a household code in [text], such as a whole pasted message.
HouseholdCode? decodeHouseholdCode(String text) {
  final match = RegExp(
    '${RegExp.escape(householdCodePrefix)}([A-Za-z0-9_-]+)',
  ).firstMatch(text);
  if (match == null) return null;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(match.group(1)!))),
    );
    if (payload
        case {'v': 1, 'r': final String repository, 't': final String token}
        when GitHubHouseholdSync.validRepository(repository) &&
            isRepositoryOnlyToken(token)) {
      return (repository: repository.toLowerCase(), token: token.trim());
    }
  } catch (_) {
    // Not a household code.
  }
  return null;
}

/// The message to send someone, with the code at the end.
String householdCodeMessage(String code) =>
    'Join our household in Remember You:\n\n'
    '1. Open Remember You. When it asks if you’re joining someone’s '
    'household, tap Got a code in a message. Already using the app? Go to '
    'Settings → Personal mode → Open household.\n'
    '2. Paste this whole message where it asks for the household code, tap '
    'Join an existing household, and pick your name.\n\n'
    '$code';
