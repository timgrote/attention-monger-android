import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/L.dart';

/// Share only the web origin. Login credentials and callback parameters
/// must never be included in a link sent to another device.
String? webAppLink(String? server) {
  final uri = Uri.tryParse(server?.trim() ?? '');
  if (uri == null ||
      !['https', 'http'].contains(uri.scheme) ||
      uri.host.isEmpty) {
    return null;
  }
  return '${uri.origin}/';
}

Future<void> copyWebAppLink(BuildContext context, String? server) async {
  final link = webAppLink(server);
  final strings = L.of(context)!;
  var message = strings.web_app_copy_failed;
  if (link != null) {
    try {
      await Clipboard.setData(ClipboardData(text: link));
      message = strings.link_copied;
    } on PlatformException {
      // Leave the address visible in Settings for manual copying.
    }
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
}
