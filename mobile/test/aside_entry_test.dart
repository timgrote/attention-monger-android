import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinepods_mobile/aside/counts.dart';
import 'package:pinepods_mobile/aside/player.dart';
import 'package:pinepods_mobile/entities/pinepods_episode.dart';
import 'package:provider/provider.dart';

void main() {
  final clean = PinepodsEpisode.fromJson({
    'podcastname': 'Test — Clean',
    'episodeid': 42,
  });
  test('reader actions are limited to clean audio with an episode ID', () {
    expect(supportsNotes(clean), isTrue);
    for (final data in [
      {'podcastname': 'Test', 'episodeid': 42},
      {'podcastname': 'Test — Clean', 'episodeid': 0},
      {'podcastname': 'Test — Clean', 'episodeid': 42, 'is_youtube': true},
    ]) {
      expect(supportsNotes(PinepodsEpisode.fromJson(data)), isFalse);
    }
  });
  testWidgets('covers and episode actions share counts and isolate accounts', (
    tester,
  ) async {
    final pending = Completer<Map<String, dynamic>>();
    var requests = 0;
    final counts = NoteCounts(
      const Stream.empty(),
      load: (server, key) async {
        requests++;
        if (key == 'first' && requests == 2) return pending.future;
        return {'42': key == 'first' ? 4 : 0};
      },
    );
    addTearDown(counts.dispose);
    counts.setAccount('https://example.org', 'first');
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: counts,
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                NoteCover(
                  episode: clean,
                  large: true,
                  child: const SizedBox.square(dimension: 96),
                ),
                NoteCover(
                  episode: clean,
                  child: const SizedBox.square(dimension: 52),
                ),
                EpisodeReadingActions(episode: clean),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.text('4 notes'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Notes · 4'), findsOneWidget);
    expect(find.text('Transcript'), findsOneWidget);
    final old = counts.refresh();
    counts.setAccount('https://example.org', 'next');
    expect(counts.forEpisode(42), isNull);
    await tester.pumpAndSettle();
    pending.complete({'42': 12});
    await old;
    await tester.pumpAndSettle();
    expect(find.text('Notes · 0'), findsOneWidget);
    expect(counts.forEpisode(42), 0);
    counts.setAccount(null, null);
    expect(counts.forEpisode(42), isNull);
  });
}
