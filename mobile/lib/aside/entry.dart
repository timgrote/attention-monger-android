part of 'player.dart';

bool supportsNotes(PinepodsEpisode e) =>
    e.episodeId > 0 && !e.isYoutube && isCleanShow(e.podcastName);

Future<void> openEpisodeReader(
  BuildContext context,
  PinepodsEpisode episode, {
  bool notes = true,
}) async {
  final server = GlobalServices.pinepodsService;
  if (server == null || !server.isAuthenticated) {
    notify(context, 'Sign in to open notes.');
    return;
  }
  final session = _Session(
    AsideApi(server.server!, server.apiKey, episode.episodeId),
    context.read<AudioPlayerService>(),
    episode: episode,
  );
  final theme = asidePlayerTheme(context);
  try {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      enableDrag: false,
      builder: (_) => Theme(
        data: theme,
        child: _Reader(session: session, showNotes: notes),
      ),
    );
  } finally {
    session.dispose();
  }
}

/// A compact counter sits on the cover. The entire pill opens the conversation.
class NoteCover extends StatelessWidget {
  const NoteCover({
    super.key,
    required this.episode,
    required this.child,
    this.large = false,
  });
  final PinepodsEpisode episode;
  final Widget child;
  final bool large;
  @override
  Widget build(BuildContext context) {
    if (!supportsNotes(episode)) return child;
    final count = context.select<NoteCounts?, int?>(
      (c) => c?.forEpisode(episode.episodeId),
    );
    final label = count == null
        ? 'Notes'
        : '$count ${count == 1 ? "note" : "notes"}';
    return Stack(
      children: [
        child,
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 44,
          child: Semantics(
            button: true,
            label: 'Open $label',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => openEpisodeReader(context, episode),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  margin: const EdgeInsets.all(3),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xED152F30),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 14,
                          color: Color(0xFFA3EDDB),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          large ? label : (count?.toString() ?? '–'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class EpisodeReadingActions extends StatelessWidget {
  const EpisodeReadingActions({super.key, required this.episode});
  final PinepodsEpisode episode;
  @override
  Widget build(BuildContext context) {
    if (!supportsNotes(episode)) return const SizedBox.shrink();
    final count = context.select<NoteCounts?, int?>(
      (c) => c?.forEpisode(episode.episodeId),
    );
    return Theme(
      data: asidePlayerTheme(context),
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => openEpisodeReader(context, episode),
                icon: const Icon(Icons.forum_outlined, size: 19),
                label: Text(count == null ? 'Notes' : 'Notes · $count'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () =>
                    openEpisodeReader(context, episode, notes: false),
                icon: const Icon(Icons.subject, size: 19),
                label: const Text('Transcript'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
