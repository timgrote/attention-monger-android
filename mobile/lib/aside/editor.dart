part of 'player.dart';

class _Editor extends StatefulWidget {
  const _Editor({required this.session, required this.ms, this.root});
  final _Session session;
  final int ms;
  final Json? root;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final controller = TextEditingController();
  final recorder = AudioRecorder();
  final watch = Stopwatch();
  final id = ids.v4();
  _Session get session => widget.session;
  late final Json prefs = session.profile!;
  late bool shared = prefs['visibility'] == 'public';
  late bool automatic = prefs['automatic'] == true;
  File? file;
  bool recording = false,
      paused = false,
      dictating = false,
      busy = false,
      sending = false;
  String? error, progress;
  Timer? ticker;
  StreamSubscription<AudioState>? events;
  @override
  void initState() {
    super.initState();
    events = session.audio.playingState?.listen((state) {
      if (mounted && recording && state == AudioState.playing) {
        session.audio.pause();
      }
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    events?.cancel();
    controller.dispose();
    unawaited(cleanup());
    super.dispose();
  }

  Future<void> cleanup() async {
    try {
      if (recording) await recorder.cancel();
    } finally {
      await recorder.dispose();
      await removeFile();
    }
  }

  Future<void> removeFile() async {
    final f = file;
    file = null;
    if (f != null && await f.exists()) await f.delete();
  }

  Future<void> run(Future<void> Function() operation) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await operation();
    } catch (e) {
      if (mounted) setState(() => error = problem(e));
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          sending = false;
          progress = null;
        });
      }
    }
  }

  Future<void> discard() async {
    if (recording) {
      ticker?.cancel();
      watch.stop();
      await recorder.cancel();
      recording = false;
    }
    if (mounted) Navigator.pop(context, false);
  }

  Future<void> start(bool dictate) async {
    if (!await recorder.hasPermission()) {
      throw const AsideError('Allow microphone access to record a note.');
    }
    if (!mounted || !session.current) return;
    if (session.playing) await session.audio.pause();
    final directory = await getTemporaryDirectory();
    final capture = File('${directory.path}/aside-${ids.v4()}.m4a');
    try {
      await recorder.start(
        const RecordConfig(bitRate: 64000, numChannels: 1),
        path: capture.path,
      );
    } catch (_) {
      throw const AsideError('Could not start the microphone.');
    }
    file = capture;
    recording = true;
    paused = false;
    dictating = dictate;
    watch
      ..reset()
      ..start();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> togglePause() async {
    if (paused) {
      await recorder.resume();
      watch.start();
    } else {
      await recorder.pause();
      watch.stop();
    }
    paused = !paused;
  }

  Future<void> stop() async {
    final path = await recorder.stop();
    ticker?.cancel();
    watch.stop();
    recording = false;
    paused = false;
    if (path == null || file == null || !await file!.exists()) {
      file = null;
      throw const AsideError('Recording was interrupted. Try again.');
    }
    if (dictating) {
      setState(() => progress = 'Transcribing privately…');
      try {
        final words = await session.api.dictate(
          file!,
          () => !mounted || !session.current,
        );
        if (mounted) controller.text = words;
      } finally {
        await removeFile();
        dictating = false;
      }
    } else if (automatic) {
      await post();
    }
  }

  Future<void> post() async {
    if (!session.current) {
      throw const AsideError(
        'Episode changed. Close this draft and try again.',
      );
    }
    final text = controller.text.trim();
    final clip = file;
    if (clip == null && text.isEmpty) {
      throw const AsideError('Write a thought or record audio first.');
    }
    setState(() {
      sending = true;
      progress = clip == null ? 'Posting…' : 'Uploading recording…';
    });
    final size = clip == null
        ? 0
        : await session.api.upload(
            id,
            clip,
            () => !mounted || !session.current,
          );
    if (!mounted || !session.current) return;
    await session.api.request(
      'notes/$id',
      method: 'PUT',
      body: {
        'episode': prefs['episode'],
        'edited_ms': widget.ms,
        'size': size,
        'caption': text,
        'mime': clip == null ? 'text/plain' : 'audio/mp4',
        if (widget.root != null)
          'root': widget.root!['root']
        else
          'visibility': shared ? 'public' : 'private',
      },
    );
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> setDefaults() async {
    final saved = await session.api.request(
      'settings',
      method: 'PUT',
      body: {
        'visibility': shared ? 'public' : 'private',
        'automatic': automatic,
      },
    );
    prefs.addAll(saved);
    if (mounted) notify(context, 'Note defaults saved');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final root = widget.root;
    return PopScope(
      canPop: !busy && !recording && controller.text.isEmpty && file == null,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${root == null ? "Note" : "Reply to ${root["name"]}"} · ${clock(widget.ms)}',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: busy && (!dictating || sending || recording)
                        ? null
                        : discard,
                    child: const Text('Discard'),
                  ),
                ],
              ),
              if (root != null)
                Text(
                  root['visibility'] == 'public'
                      ? 'Public reply · Everyone on this server'
                      : 'Shared with this thread',
                )
              else if (!recording)
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      label: Text('Public'),
                      icon: Icon(Icons.people_outline),
                    ),
                    ButtonSegment(
                      value: false,
                      label: Text('Private'),
                      icon: Icon(Icons.lock_outline),
                    ),
                  ],
                  selected: {shared},
                  onSelectionChanged: busy
                      ? null
                      : (s) => setState(() => shared = s.first),
                ),
              const SizedBox(height: 12),
              if (recording) ...[
                Text(
                  '${dictating
                      ? "Dictating"
                      : paused
                      ? "Paused"
                      : "Recording"} · ${clock(watch.elapsedMilliseconds)}',
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy ? null : () => run(togglePause),
                        child: Text(paused ? 'Resume' : 'Pause'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: busy ? null : () => run(stop),
                        icon: const Icon(Icons.stop),
                        label: Text(
                          automatic && !dictating ? 'Stop & post' : 'Stop',
                        ),
                      ),
                    ),
                  ],
                ),
              ] else if (progress == null) ...[
                if (file != null)
                  Text(
                    'Audio · ${clock(watch.elapsedMilliseconds)} · Transcript generated after posting',
                  ),
                TextField(
                  controller: controller,
                  onChanged: (_) => setState(() {}),
                  enabled: !busy,
                  minLines: 2,
                  maxLines: 6,
                  maxLength: file == null ? 100000 : 500,
                  decoration: InputDecoration(
                    hintText: file == null
                        ? 'Write a thought…'
                        : 'Optional summary',
                    counterText: '',
                  ),
                ),
                if (file == null)
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: busy || controller.text.isNotEmpty
                            ? null
                            : () => run(() => start(true)),
                        icon: const Icon(Icons.mic_none),
                        label: const Text('Dictate text'),
                      ),
                      TextButton.icon(
                        onPressed: busy || controller.text.length > 500
                            ? null
                            : () => run(() => start(false)),
                        icon: const Icon(Icons.graphic_eq),
                        label: const Text('Record audio'),
                      ),
                    ],
                  ),
                if (root == null)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Note defaults'),
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Post audio when I stop'),
                        value: automatic,
                        onChanged: busy
                            ? null
                            : (v) => setState(() => automatic = v),
                      ),
                      TextButton(
                        onPressed: busy ? null : () => run(setDefaults),
                        child: const Text(
                          'Save audience and recording defaults',
                        ),
                      ),
                    ],
                  ),
                FilledButton(
                  onPressed: busy ? null : () => run(post),
                  child: Text(
                    root != null
                        ? 'Post reply'
                        : shared
                        ? 'Post to everyone'
                        : 'Save privately',
                  ),
                ),
              ],
              if (progress != null) ...[
                const LinearProgressIndicator(),
                Text(progress!),
              ],
              if (error != null)
                Text(error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ),
        ),
      ),
    );
  }
}
