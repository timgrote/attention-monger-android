import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinepods_mobile/aside/library.dart';
import 'package:pinepods_mobile/aside/web_link.dart';
import 'package:pinepods_mobile/l10n/app_localizations.dart';

void main() {
  test(
    'the web link uses the selected server without account or session data',
    () {
      expect(webAppLink(defaultServer), '$defaultServer/');
      expect(
        webAppLink(
          'https://user:pass@example.org:8448/auth/token?key=value#login',
        ),
        'https://example.org:8448/',
      );
      for (final bad in [
        null,
        '',
        'file:///example',
        'example.org',
        'https://',
      ]) {
        expect(webAppLink(bad), isNull);
      }
    },
  );
  for (final denied in [false, true]) {
    testWidgets('clipboard result with permission denied = $denied', (
      tester,
    ) async {
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          if (denied) throw PlatformException(code: 'denied');
          copied = call.arguments['text'];
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    copyWebAppLink(context, '$defaultServer/?token=private'),
                child: const Text('Copy web app link'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Copy web app link'));
      await tester.pumpAndSettle();
      expect(copied, denied ? null : '$defaultServer/');
      expect(
        find.text(denied ? 'Couldn’t copy the web app link.' : 'Link copied'),
        findsOneWidget,
      );
    });
  }
}
