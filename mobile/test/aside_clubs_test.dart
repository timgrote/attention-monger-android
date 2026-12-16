import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinepods_mobile/aside/api.dart';
import 'package:pinepods_mobile/aside/clubs.dart';

void main() {
  testWidgets('a listener accepts an invitation and sees the member list', (
    tester,
  ) async {
    var joined = false;
    final api = AsideApi(
      'https://test.invalid',
      'test',
      0,
      client: MockClient((request) async {
        expect(request.headers['Api-Key'], 'test');
        if (request.method == 'PUT') {
          expect(request.url.path, '/aside-api/v1/clubs/abc/membership');
          expect(request.headers['X-Voice-Notes'], '1');
          joined = true;
          return http.Response('', 204);
        }
        return http.Response(
          jsonEncode({
            'uid': 2,
            'tag': 'Mark#2',
            'clubs': [
              {
                'id': 'abc',
                'owner': 1,
                'name': 'Sunday walks',
                'accepted': joined ? 1 : 0,
                'members': [
                  {'tag': 'Tim#1', 'uid': 1, 'accepted': 1},
                  if (joined) {'tag': 'Mark#2', 'uid': 2, 'accepted': 1},
                ],
              },
            ],
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(MaterialApp(home: PodcastClubs(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Sunday walks'), findsOneWidget);
    await tester.tap(find.text('Join club'));
    await tester.pumpAndSettle();
    expect(joined, isTrue);
    expect(find.text('Leave club'), findsOneWidget);
    expect(find.text('Invite listener'), findsNothing);
  });
}
