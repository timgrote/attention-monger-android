import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' as clips;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '../services/audio/audio_player_service.dart';
import '../services/audio/native_audio_player_service.dart';
import '../services/global_services.dart';
import 'package:provider/provider.dart';
import '../entities/pinepods_episode.dart';
import 'library.dart';
import 'counts.dart';
import 'api.dart';
import 'broom.dart';
import 'quick.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'note_input.dart';
import 'moments.dart';
import '../bloc/settings/settings_bloc.dart';
import '../ui/podcast/skip_interval_icon.dart';
import '../ui/icons/phosphor_icons.dart';

part 'entry.dart';
part 'editor.dart';
part 'reader.dart';

// Some server themes supply dark accents on dark surfaces. Give the
// transcript and its modal sheets a matching pair of foreground colors.
ThemeData asidePlayerTheme(BuildContext context) {
  final theme = Theme.of(context);
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xff458578),
    brightness: theme.brightness,
  );
  return theme.copyWith(
    colorScheme: colors,
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: colors.primary),
    ),
    filledButtonTheme: const FilledButtonThemeData(),
  );
}

void notify(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
    );
}

String problem(Object e) =>
    e is AsideError ? e.message : 'Could not reach Cleanroom. Please retry.';

class AsidePlayer extends StatefulWidget {
  const AsidePlayer({
    super.key,
    required this.id,
    required this.player,
    required this.scrubber,
    required this.transport,
    required this.duration,
  });
  final int id, duration;
  final AudioPlayerService player;
  final Widget scrubber, transport;
  @override
  State<AsidePlayer> createState() => _AsidePlayerState();
}

class _Session extends ChangeNotifier {
  _Session(this.api, this.audio, {this.episode});
  final PinepodsEpisode? episode;
  final AsideApi api;
  final AudioPlayerService audio;
  Json? profile;
  Rows markers = [];
  final ended = Completer<void>();
  bool get loaded {
    final service = GlobalServices.pinepodsAudioService;
    return service?.currentEpisodeId == api.id &&
        service?.isYoutube == false &&
        audio.nowPlaying != null;
  }

  // A reader opened from a card belongs to that episode, independently of
  // what the mini player is playing. Only explicit playback changes tracks.
  bool get current => !ended.isCompleted && (episode != null || loaded);
  int get position => loaded
      ? audio.playPosition?.valueOrNull?.position.inMilliseconds ?? 0
      : (episode?.listenDuration ?? 0) * 1000;
  bool get audioPlaying =>
      audio.playingState?.valueOrNull == AudioState.playing;
  bool get playing => loaded && audioPlaying;

  Future<void> refresh() async {
    if (episode != null) return;
    final result = await api.request('${api.player}/markers');
    if (!current) return;
    markers = (result as List).cast<Json>();
    notifyListeners();
  }

  Future<void> start([int? ms]) async {
    if (!current) return;
    if (!loaded) {
      final service = GlobalServices.pinepodsAudioService;
      if (service == null || episode == null) {
        throw const AsideError('Player unavailable.');
      }
      await service.playPinepodsEpisode(
        pinepodsEpisode: episode!,
        startAt: ms == null ? null : ms / 1000,
      );
      return;
    }
    if (ms == null) {
      await audio.play();
      return;
    }
    await seekLoaded(ms);
    if (current && !playing) await audio.play();
  }

  Future<void> seekLoaded(int ms) async {
    if (!current || !loaded) return;
    final player = audio;
    if (player is NativeAudioPlayerService) {
      await player.seekMilliseconds(ms);
    } else {
      await player.seek(position: ms ~/ 1000);
    }
  }

  Future<void> mark(BuildContext context, int ms) async {
    if (!current) return;
    try {
      await api.request(
        '${api.highlights}/${ids.v4()}',
        method: 'PUT',
        body: {'edited_ms': ms},
      );
      if (context.mounted) notify(context, 'Shared highlight at ${clock(ms)}');
      await refresh();
    } catch (e) {
      if (context.mounted) notify(context, problem(e));
    }
  }

  Future<bool> compose(BuildContext context, int ms, {Json? root}) async {
    if (!current) return false;
    final resume = audioPlaying;
    final previous = audio.nowPlaying;
    if (resume) await audio.pause();
    try {
      profile = await api.request(api.player);
      if (!context.mounted || !current) return false;
      final posted = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        isDismissible: false,
        enableDrag: false,
        builder: (_) => _Editor(session: this, ms: ms, root: root),
      );
      if (posted == true && current) {
        if (context.mounted) context.read<NoteCounts?>()?.refresh();
        if (context.mounted) {
          notify(
            context,
            root == null ? 'Note saved at ${clock(ms)}' : 'Reply saved',
          );
        }
        unawaited(refresh().catchError((_) {}));
        return true;
      }
    } catch (e) {
      if (context.mounted) notify(context, problem(e));
    } finally {
      if (resume &&
          current &&
          !audioPlaying &&
          identical(previous, audio.nowPlaying)) {
        await audio.play();
      }
    }
    return false;
  }

  @override
  void dispose() {
    ended.complete();
    api.close();
    super.dispose();
  }
}

class _AsidePlayerState extends State<AsidePlayer> {
  late final _Session session;
  @override
  void initState() {
    super.initState();
    final server = GlobalServices.pinepodsService!;
    session = _Session(
      AsideApi(server.server!, server.apiKey, widget.id),
      widget.player,
    );
    unawaited(session.refresh().catchError((_) {}));
  }

  @override
  void dispose() {
    session.dispose();
    super.dispose();
  }

  Future<void> sweep() async {
    if (!session.loaded) return;
    final ms = session.position;
    try {
      if (Platform.isAndroid) {
        if (await quickChannel.invokeMethod<bool>('sweep') != true && mounted) {
          notify(context, 'Ad reporting unavailable for this recording.');
        }
        return;
      }
      final settings = context.read<SettingsBloc>().currentSettings;
      final prefs = await SharedPreferences.getInstance();
      final id = quickKey(settings.pinepodsServer!, settings.pinepodsUserId!);
      final skip = prefs.getInt('$id.skip') ?? 30;
      if (!session.current) return;
      if (skip > 0)
        await session.seekLoaded(
          math.min(
            ms + 1000 * skip,
            widget.duration > 0 ? widget.duration * 1000 : ms + 1000 * skip,
          ),
        );
      await session.api.request(
        '${session.api.player}/sweep',
        method: 'POST',
        body: {'ms': ms},
      );
      if (mounted) notify(context, 'Thanks for helping clean this up!');
    } catch (_) {
      if (mounted) notify(context, 'Could not report this ad. Please retry.');
    }
  }

  Future<void> read([Json? marker]) async {
    if (!mounted || !session.current) return;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      enableDrag: false,
      builder: (_) => _Reader(session: session, marker: marker),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ListenableBuilder(
        listenable: session,
        builder: (_, child) {
          if (session.markers.isEmpty || widget.duration <= 0) {
            return const SizedBox.shrink();
          }
          return LayoutBuilder(
            builder: (context, box) {
              final bins = <int, Rows>{};
              final width = math.max(1.0, box.maxWidth - 36);
              for (final marker in session.markers) {
                final x =
                    ((marker['ms'] as int) / widget.duration).clamp(0, 1) *
                    width;
                final bin = bins.keys.lastOrNull;
                (bins[bin != null && x - bin < 36 ? bin : x.round()] ??= [])
                    .add(marker);
              }
              return SizedBox(
                height: 36,
                child: Stack(
                  children: [
                    for (final group in bins.entries)
                      Positioned(
                        left: group.key.toDouble(),
                        child: IconButton(
                          constraints: const BoxConstraints.tightFor(
                            width: 36,
                            height: 36,
                          ),
                          padding: EdgeInsets.zero,
                          tooltip: group.value.length == 1
                              ? momentTitle(group.value.first)
                              : '${group.value.length} nearby moments',
                          icon: Badge(
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.secondaryContainer,
                            textColor: Theme.of(
                              context,
                            ).colorScheme.onSecondaryContainer,
                            isLabelVisible: group.value.length > 1,
                            label: Text('${group.value.length}'),
                            child: group.value.first['kind'] == 'highlight'
                                ? const Icon(
                                    Icons.thumb_up_rounded,
                                    size: 19,
                                    color: Colors.amber,
                                  )
                                : Icon(
                                    Icons.chat_bubble_rounded,
                                    size: 19,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                          ),
                          onPressed: () async {
                            final choice = await showModalBottomSheet<Json>(
                              context: context,
                              showDragHandle: true,
                              builder: (ctx) =>
                                  MomentPicker(markers: group.value),
                            );
                            if (choice != null && mounted) await read(choice);
                          },
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
      widget.scrubber,
      const SizedBox(height: 4),
      widget.transport,
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            IconButton.filledTonal(
              tooltip: 'Note',
              icon: const Icon(Icons.edit_note_rounded),
              onPressed: () => session.compose(context, session.position),
            ),
            IconButton.filledTonal(
              tooltip: 'Share a highlight',
              icon: const Icon(Icons.thumb_up_alt_outlined),
              onPressed: () => session.mark(context, session.position),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: read,
                icon: const Icon(Icons.subject),
                label: const Text(
                  'Transcript',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Broom(onSweep: sweep),
          ],
        ),
      ),
    ],
  );
}
