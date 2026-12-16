import 'package:flutter/material.dart';
import 'package:pinepods_mobile/aside/note_input.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinepods_mobile/aside/api.dart';
import 'package:pinepods_mobile/aside/library.dart';

void main() {
  test('filter only shared clean shows', () {
    expect(isCleanShow('Lex Fridman — Clean '), isTrue);
    expect(isCleanShow('Clean Living'), isFalse);
    expect(isCleanShow(null), isFalse);
  });
  test('align comments with the nearest passage and retain missing chunks', () {
    final rows = <Json>[
      {'start': 200, 'end': 1300, 'paragraph': 1},
      {'start': 1500, 'end': 2000, 'paragraph': 1},
      {'start': 80000, 'end': 83000, 'paragraph': 2},
    ];
    expect(passageAt(rows, 0), 0);
    expect(passageAt(rows, 1450), 1);
    expect(passageAt(rows, 80000), 2);
    expect(passageAt([], 300), -1);
    final groups = PassageIndex(
      rows,
      [
        {'seek_ms': 1450},
        {'seek_ms': 1450},
        {'seek_ms': 50000},
      ],
      [
        {'ms': 0, 'focus_ms': 81000, 'scope': 'paragraph'},
      ],
    );
    expect(groups.threads[1], hasLength(2));
    expect(groups.threads[-1], hasLength(1));
    expect(groups.marks.keys, [2]);
    expect(groups.paragraphs, {2});
    expect(clock(3600123), '01:00:00');
  });
  test(
    'authenticated note lookup handles GUIDs and UTF-8 without redirecting credentials',
    () async {
      const guid = 'a?b=1&c=é';
      final api = AsideApi(
        'https://example.org/',
        'test',
        1434,
        client: MockClient((r) async {
          expect(r.url.path, '/aside-api/v1/notes');
          expect(r.url.queryParameters['episode'], guid);
          expect(r.headers['Api-Key'], 'test');
          expect(r.followRedirects, isFalse);
          return http.Response.bytes(utf8.encode('[{"caption":"📚"}]'), 200);
        }),
      );
      expect((await api.notes(guid)).single['caption'], '📚');
      await expectLater(
        api.request('https://other.test/notes'),
        throwsA(isA<AsideError>()),
      );
      api.close();
    },
  );
  test(
    'long recordings are uploaded in parts and a failed part stops the upload',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final audio = await File(
        '${dir.path}/draft',
      ).writeAsBytes(Uint8List(chunkBytes + 13));
      for (final ok in [true, false]) {
        final sizes = <int>[];
        final api = AsideApi(
          'https://example.org',
          'test',
          1,
          client: MockClient((r) async {
            expect(r.headers['X-Voice-Notes'], '1');
            expect(r.headers['Api-Key'], 'test');
            expect(
              r.url.path,
              '/aside-api/v1/notes/clip/parts/${sizes.length}',
            );
            sizes.add(r.bodyBytes.length);
            return http.Response('', ok ? 204 : 500);
          }),
        );
        final upload = api.upload('clip', audio, () => false);
        if (ok) {
          expect(await upload, chunkBytes + 13);
        } else {
          await expectLater(upload, throwsA(isA<AsideError>()));
        }
        expect(sizes, [chunkBytes, if (ok) 13]);
        api.close();
      }
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final hasAudio in [false, true]) {
      testWidgets('$platform note keyboard on open, hasAudio=$hasAudio', (
        tester,
      ) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => NoteInput(
                      controller: controller,
                      enabled: true,
                      hasAudio: hasAudio,
                      onChanged: (_) {},
                      record: () {},
                    ),
                  ),
                  child: const Text('Note'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Note'));
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, !hasAudio);
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .focusNode
              .hasFocus,
          !hasAudio,
        );
        expect(find.text('Dictate text'), findsNothing);
        expect(
          find.text('Record audio'),
          hasAudio ? findsNothing : findsOneWidget,
        );
        if (!hasAudio) {
          tester.testTextInput.enterText('A thought');
          await tester.pump();
          expect(controller.text, 'A thought');
        }
      });
    }
  }
}
