import 'package:flutter/material.dart';
import '../entities/pinepods_episode.dart';
import '../entities/app_settings.dart';
import 'api.dart';
import 'broom.dart';

final playerNavigator = GlobalKey<NavigatorState>();

Uri liveUri(String server, String path) {
  if (!RegExp(r'^live/stream-[a-f0-9]{48}/index\.m3u8$').hasMatch(path)) {
    throw const FormatException('Invalid Cleanroom stream');
  }
  return Uri.parse(
    '${server.replaceFirst(RegExp(r"/+$"), "")}/aside-api/v1/$path',
  );
}

typedef EditionResolver =
    Future<Edition?> Function(AppSettings, PinepodsEpisode);

typedef Edition = ({int? clean, Uri? stream});
const original = (clean: null, stream: null);

Future<Edition?> prepareEdition(
  AppSettings settings,
  PinepodsEpisode episode,
) async {
  final server = settings.pinepodsServer;
  final key = settings.pinepodsApiKey;
  if (server == null || key == null) return original;
  final api = AsideApi(server, key, episode.episodeId);
  final id = episode.episodeId > 0 ? episode.episodeId : 0;
  Future<Json> poll() async =>
      await api.request(
            'player/$id/live',
            method: 'POST',
            body: id == 0 ? {'enclosure': episode.episodeUrl} : {},
          )
          as Json;
  try {
    Json state;
    try {
      state = await poll();
    } catch (_) {
      state = {'error': true};
    }
    if (state['clean_id'] is int) {
      return (clean: state['clean_id'] as int, stream: null);
    }
    final context = playerNavigator.currentContext;
    if (context == null || !context.mounted) return null;
    return await showDialog<Edition>(
      context: context,
      builder: (_) => _Preparing(initial: state, poll: poll, server: server),
    );
  } finally {
    api.close();
  }
}

class _Preparing extends StatefulWidget {
  const _Preparing({
    required this.initial,
    required this.poll,
    required this.server,
  });
  final Json initial;
  final Future<Json> Function() poll;
  final String server;
  @override
  State<_Preparing> createState() => _PreparingState();
}

class _PreparingState extends State<_Preparing> {
  late Json data = widget.initial;
  String? get error => data['unavailable'] == true
      ? 'Subscribe to this public show first, then try again after the library syncs.'
      : data['failed'] == true || data['error'] == true
      ? 'Clean audio is unavailable. Please try again later.'
      : null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => wait());
  }

  Future<void> wait() async {
    try {
      while (error == null) {
        if (!mounted) return;
        if (ModalRoute.of(context)?.isCurrent != true) return;
        if (data['clean_id'] is int || data['path'] is String) {
          Navigator.pop<Edition>(context, (
            clean: data['clean_id'] as int?,
            stream: data['path'] == null
                ? null
                : liveUri(widget.server, data['path']),
          ));
          return;
        }
        await Future<void>.delayed(const Duration(seconds: 4));
        if (!mounted) return;
        final result = await widget.poll();
        if (mounted) setState(() => data = result);
      }
    } catch (_) {
      if (mounted) setState(() => data = {'error': true});
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Column(
      children: [
        if (error == null) const Broom(),
        Text(error == null ? 'Sweeping out ads…' : 'Clean audio unavailable'),
      ],
    ),
    content: Text(
      error ??
          (data['queued'] == true
              ? 'Waiting for the cleaner…'
              : '${data["seconds"] ?? 0} of 120 seconds ready. Playback will start automatically.'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: () => Navigator.pop<Edition>(context, original),
        child: const Text('Play original with ads'),
      ),
    ],
  );
}
