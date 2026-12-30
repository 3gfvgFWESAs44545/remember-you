import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../log_error.dart';

/// A saved link, when it's one that can be opened.
Uri? webLink(String? value) {
  final uri = Uri.tryParse((value ?? '').trim());
  if (uri == null ||
      !{'https', 'http'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

/// Opens a link in the browser, and says so if nothing could.
Future<void> openWebLink(BuildContext context, Uri link) async {
  var opened = false;
  try {
    opened = await launchUrl(link, mode: LaunchMode.externalApplication);
  } catch (error, stack) {
    logError(error, stack);
  }
  if (opened || !context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Could not open this link.')));
}
