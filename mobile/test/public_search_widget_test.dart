import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pinepods_mobile/bloc/settings/settings_bloc.dart';
import 'package:pinepods_mobile/entities/app_settings.dart';
import 'package:pinepods_mobile/l10n/app_localizations.dart';
import 'package:pinepods_mobile/ui/pinepods/search.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Settings extends Mock implements SettingsBloc {}

void main() {
  testWidgets(
    'episode query opens public podcast search without a provider choice',
    (tester) async {
      final settings = _Settings();
      when(() => settings.currentSettings).thenReturn(
        AppSettings.sensibleDefaults().copyWith(
          pinepodsServer: 'https://example.org',
          pinepodsApiKey: 'test-key',
        ),
      );
      SharedPreferences.setMockInitialValues({});
      final query = TextEditingController(text: '  field notes  ');
      addTearDown(query.dispose);
      final searches = <Uri>[];
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            Provider<SettingsBloc>.value(
              value: settings,
              child: MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                home: Scaffold(body: FindPodcasts(query: query)),
              ),
            ),
          );
          await tester.tap(find.text('Search for new podcasts'));
          await tester.pumpAndSettle();
          expect(searches.single.queryParameters, {
            'query': 'field notes',
            'index': 'podcast_index',
          });
          expect(find.text('Field Notes Radio'), findsOneWidget);
          await tester.enterText(find.byType(TextField), 'new show');
          await tester.pump();
          expect(find.text('Field Notes Radio'), findsNothing);
          expect(find.text('No podcasts found'), findsNothing);
          expect(searches, hasLength(1));
        },
        () => MockClient((request) async {
          searches.add(request.url);
          return http.Response(
            '{"feeds":[{"id":1,"title":"Field Notes Radio","url":"https://example.org/feed"}]}',
            200,
          );
        }),
      );
    },
  );
}
