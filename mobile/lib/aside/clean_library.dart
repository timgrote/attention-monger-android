import 'package:pinepods_mobile/aside/savings.dart';
import 'clubs.dart';
import 'package:pinepods_mobile/aside/player.dart';
import 'package:flutter/material.dart';
import 'package:pinepods_mobile/ui/pinepods/search.dart' show FindPodcasts;
import '../entities/pinepods_episode.dart';
import '../services/pinepods/pinepods_service.dart';
import 'package:provider/provider.dart';
import 'counts.dart';
import 'library.dart';
import 'api.dart';

class CleanLibrary extends StatefulWidget {
  const CleanLibrary({
    super.key,
    required this.api,
    required this.userId,
    required this.play,
  });
  final PinepodsService api;
  final int userId;
  final Future<void> Function(PinepodsEpisode) play;
  @override
  State<CleanLibrary> createState() => _LibraryState();
}

class _LibraryState extends State<CleanLibrary> {
  late Future<List<PinepodsEpisode>> _items = cleanLibrary(
    widget.api,
    widget.userId,
  );
  String? filter;
  int? playing;
  Future<void> refresh() async {
    context.read<NoteCounts?>()?.refresh();
    context.read<AdSavings?>()?.refresh();
    setState(() {
      filter = null;
      _items = cleanLibrary(widget.api, widget.userId);
    });
    try {
      await _items;
    } catch (_) {
      /* FutureBuilder displays the retry action. */
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Clean library'),
      actions: [
        const FindPodcasts(compact: true),
        IconButton(
          icon: const Icon(Icons.groups_outlined),
          tooltip: 'Podcast clubs',
          onPressed: () async {
            final api = AsideApi(widget.api.server!, widget.api.apiKey, 0);
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => PodcastClubs(api: api)),
            );
            if (context.mounted) context.read<NoteCounts?>()?.refresh();
          },
        ),
        IconButton(
          onPressed: refresh,
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
        ),
      ],
    ),
    body: FutureBuilder<List<PinepodsEpisode>>(
      future: _items,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: refresh,
              child: const Text('Library unavailable · Retry'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snapshot.data!;
        if (all.isEmpty) {
          return const Center(child: Text('No clean episodes yet.'));
        }
        final shows = all.map((e) => e.podcastName).toSet();
        final items = all
            .where((e) => filter == null || e.podcastName == filter)
            .toList();
        return SafeArea(
          child: Column(
            children: [
              const SavedTime(),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (final name in <String?>[null, ...shows])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            name?.replaceFirst(' — Clean', '') ?? 'All shows',
                          ),
                          selected: filter == name,
                          onSelected: (_) => setState(() => filter = name),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: refresh,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final ep = items[i];
                      final elapsed = ep.listenDuration ?? 0;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                        leading: NoteCover(
                          episode: ep,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              ep.episodeArtwork,
                              width: 52,
                              height: 52,
                              fit: BoxFit.cover,
                              errorBuilder: (_, a, b) =>
                                  const Icon(Icons.podcasts, size: 42),
                            ),
                          ),
                        ),
                        title: Text(
                          ep.episodeTitle,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${ep.podcastName}\n${ep.completed
                                  ? "Played"
                                  : elapsed > 0
                                  ? "Resume at ${clock(elapsed * 1000)}"
                                  : clock(ep.episodeDuration * 1000)}',
                            ),
                            CutTime(ep.episodeId),
                          ],
                        ),
                        trailing: playing == ep.episodeId
                            ? const CircularProgressIndicator()
                            : const Icon(
                                Icons.play_circle_fill_rounded,
                                size: 32,
                              ),
                        onTap: playing != null
                            ? null
                            : () async {
                                setState(() => playing = ep.episodeId);
                                try {
                                  await widget.play(ep);
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Could not play episode.',
                                        ),
                                      ),
                                    );
                                  }
                                } finally {
                                  if (mounted) setState(() => playing = null);
                                }
                              },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
