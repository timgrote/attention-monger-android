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
    'long dictation is chunked, private and cleared even on failure',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final audio = await File(
        '${dir.path}/draft',
      ).writeAsBytes(Uint8List(chunkBytes + 13));
      for (final ok in [true, false]) {
        final sizes = <int>[];
        final methods = <String>[];
        final api = AsideApi(
          'https://example.org',
          'test',
          1,
          client: MockClient((r) async {
            expect(r.headers['X-Voice-Notes'], '1');
            expect(r.headers['Api-Key'], 'test');
            if (r.url.path.contains('/parts/')) {
              expect(r.url.pathSegments.last, sizes.length.toString());
              sizes.add(r.bodyBytes.length);
              return http.Response('', 204);
            }
            expect(r.url.path, contains('/dictations/'));
            methods.add(r.method);
            if (r.method == 'DELETE') return http.Response('', 204);
            expect(jsonDecode(r.body)['size'], chunkBytes + 13);
            return http.Response(
              '{"state":"ready","body":"book"}',
              ok ? 200 : 500,
            );
          }),
        );
        final draft = api.dictate(audio, () => false);
        if (ok) {
          expect(await draft, 'book');
        } else {
          await expectLater(draft, throwsA(isA<AsideError>()));
        }
        expect(sizes, [chunkBytes, 13]);
        expect(methods, ['PUT', 'DELETE']);
        api.close();
      }
    },
  );
}
