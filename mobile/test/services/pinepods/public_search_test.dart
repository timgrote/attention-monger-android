import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pinepods_mobile/entities/pinepods_search.dart';
import 'package:pinepods_mobile/services/pinepods/pinepods_service.dart';

void main() {
  const query = 'Jazz & café';
  final calls = <String>[];
  PinepodsService service(http.Response first, {int fallbackStatus = 200}) {
    calls.clear();
    return PinepodsService(
      client: MockClient((request) async {
        expect(request.url.host, 'example.org');
        expect(request.url.path, '/api/data/proxy_search');
        expect(request.headers['Api-Key'], 'test-key');
        expect(request.url.queryParameters['query'], query);
        final index = request.url.queryParameters['index']!;
        calls.add(index);
        if (index == 'podcast_index') return first;
        expect(index, 'itunes');
        return http.Response.bytes(
          utf8.encode(
            '{"results":[{"trackName":"Café","feedUrl":"https://example.org/rss"}]}',
          ),
          fallbackStatus,
        );
      }),
    )..setCredentials('https://example.org/', 'test-key');
  }

  test('no provider or extra configuration needed for a new search', () async {
    final api = service(
      http.Response(
        '{"feeds":[{"id":1,"title":"Jazz","url":"https://example.org/rss"}]}',
        200,
      ),
    );
    final result = await api.searchPodcasts('  $query ');
    expect(result.getUnifiedPodcasts().single.title, 'Jazz');
    expect(calls, ['podcast_index']);
  });

  test('does not repeat the server’s Apple search when both are empty', () async {
    final api = service(http.Response('{"resultCount":0,"results":[]}', 200));
    final result = await api.searchPodcasts(query);
    expect(result.getUnifiedPodcasts(), isEmpty);
    expect(calls, ['podcast_index']);
  });

  for (final response in [
    http.Response('{"feeds":[]}', 200),
    http.Response('unavailable', 502),
    http.Response('<html>', 200),
    http.Response('{"feeds":[{"id":"bad"}]}', 200),
  ]) {
    test('automatic fallback for ${response.body}', () async {
      final result = await service(response).searchPodcasts(query);
      expect(calls, ['podcast_index', 'itunes']);
      expect(result.getUnifiedPodcasts().single.title, 'Café');
    });
  }

  test(
    'explicit provider and blank queries never trigger a fallback',
    () async {
      final api = service(http.Response('{"feeds":[]}', 200));
      await api.searchPodcasts('  ');
      expect(calls, isEmpty);
      await api.searchPodcasts(query, SearchProvider.podcastIndex);
      expect(calls, ['podcast_index']);
      await api.searchPodcasts(query, SearchProvider.itunes);
      expect(calls, ['podcast_index', 'itunes']);
    },
  );

  test(
    'authentication failure is not retried against a second index',
    () async {
      final api = service(http.Response('unauthorized', 401));
      await expectLater(api.searchPodcasts(query), throwsStateError);
      expect(calls, ['podcast_index']);
    },
  );

  test('two unavailable directories produce a retryable error', () async {
    final api = service(http.Response('unavailable', 502), fallbackStatus: 503);
    await expectLater(api.searchPodcasts(query), throwsException);
    expect(calls, ['podcast_index', 'itunes']);
  });
}
