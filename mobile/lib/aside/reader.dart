part of 'player.dart';

class _Reader extends StatefulWidget {
  const _Reader({required this.session, this.marker, this.showNotes = false});
  final _Session session;
  final Json? marker;
  final bool showNotes;
  @override
  State<_Reader> createState() => _ReaderState();
}

class _ReaderState extends State<_Reader> {
  _Session get s => widget.session;
  AsideApi get api => s.api;
  final scroll = ItemScrollController();
  final visible = ItemPositionsListener.create();
  int? selectedPassage, dragMs, pendingMs;
  final expanded = <int>{};
  final position = ValueNotifier(0);
  final voice = clips.AudioPlayer();
  StreamSubscription? updates, playback;
  Rows rows = [], notes = [];
  late bool notesView = widget.showNotes;
  bool starting = false;
  bool reloadPending = false;
  final noteScroll = ScrollController();
  String? transcriptError, transcriptRevision;

  PassageIndex? index;
  Json? moving;
  int initial = 0;
  double height = .91;
  bool follow = true, loading = false;
  String? error;
  @override
  void initState() {
    super.initState();
    // A car or headset can change the episode behind the sheet. Remove
    // only this reader, leaving any open draft available to copy or discard.
    s.ended.future.then((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        Navigator.of(context).removeRoute(route);
      }
    });
    follow = widget.marker == null;
    position.value = s.position;
    updates = s.audio.playPosition?.listen((event) {
      if (!mounted || !s.current || !s.loaded) return;
      final ms = event.position.inMilliseconds;
      final changed = passageAt(rows, position.value) != passageAt(rows, ms);
      pendingMs = null;
      position.value = ms;
      if (changed && follow && dragMs == null && !notesView) jump();
    });
    playback = s.audio.playingState?.listen((state) {
      if (state == AudioState.playing) voice.stop();
    });
    load();
  }

  @override
  void dispose() {
    updates?.cancel();
    playback?.cancel();
    voice.dispose();
    noteScroll.dispose();
    position.dispose();
    super.dispose();
  }

  void jump() {
    final target = passageAt(rows, position.value);
    if (!notesView && target >= 0 && scroll.isAttached) {
      scroll.scrollTo(
        index: target,
        alignment: .24,
        duration: const Duration(milliseconds: 280),
      );
    }
  }

  Future<void> load({int? reveal}) async {
    if (!s.current) return;
    if (loading) {
      reloadPending = true;
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      s.profile ??= await api.request(api.player);
      final comments = await api.notes(s.profile!['episode']);
      if (!mounted) return;
      setState(() {
        notes = comments;
        transcriptError = null;
      });
      Json data;
      try {
        data = await api.request(api.highlights);
      } catch (e) {
        if (!mounted) return;
        transcriptError = problem(e);
        data = {'items': <Json>[], 'sentences': <Json>[]};
      }
      if (!mounted) return;
      final Rows marks = (data['items'] as List).cast<Json>();
      transcriptRevision = data['revision'] as String?;
      rows = (data['sentences'] as List).cast<Json>();
      final marker = widget.marker;
      final highlight = marks
          .where((m) => m['id'] == marker?['id'])
          .firstOrNull;
      final anchor =
          reveal ?? highlight?['focus_ms'] ?? marker?['ms'] ?? s.position;
      final target = passageAt(rows, anchor);
      if (index == null) {
        initial = target < 0 ? (marker == null ? 0 : rows.length) : target;
      }
      if (reveal != null || index == null && marker != null) {
        selectedPassage = target < 0 ? rows.length : target;
        expanded.add(target);
      }
      index = PassageIndex(rows, notes, marks);
      if (reveal != null && !notesView) {
        follow = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && scroll.isAttached) {
            scroll.jumpTo(
              index: target < 0 ? rows.length : target,
              alignment: .1,
            );
          }
        });
      }
    } catch (e) {
      error = problem(e);
    } finally {
      if (mounted) {
        setState(() => loading = false);
        if (reloadPending) {
          reloadPending = false;
          unawaited(load());
        }
      }
    }
  }

  Future<void> write(int ms, {Json? root}) async {
    await voice.stop();
    if (!mounted) return;
    if (await s.compose(context, ms, root: root) && mounted) {
      await load(reveal: ms);
    }
  }

  Future<void> edit(String path, {Json? patch}) async {
    if (patch == null &&
        await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Delete this item?'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            ) !=
            true) {
      return;
    }
    try {
      await api.request(
        path,
        method: patch == null ? 'DELETE' : 'PATCH',
        body: patch,
      );
      if (mounted && path.startsWith("notes/")) {
        context.read<NoteCounts?>()?.refresh();
      }
      await s.refresh();
      if (mounted) await load();
    } catch (e) {
      if (mounted) notify(context, problem(e));
    }
  }

  Future<void> seek(int ms) async {
    if (moving != null) {
      final h = moving!;
      setState(() => moving = null);
      await edit(
        '${api.highlights}/${h["id"]}',
        patch: {'scope': h['scope'], 'edited_ms': ms},
      );
      return;
    }
    await play(math.max(0, ms - 250));
  }

  Future<void> play([int? ms]) async {
    if (starting || !s.current) return;
    setState(() {
      starting = true;
      selectedPassage = null;
      follow = true;
    });
    try {
      await voice.stop();
      if (mounted) await s.start(ms);
      if (mounted && s.loaded) pendingMs = null;
      if (mounted && !notesView) jump();
    } catch (_) {
      if (mounted) notify(context, 'Could not start this episode. Try again.');
    } finally {
      if (mounted) setState(() => starting = false);
    }
  }

  void transcript([int? ms]) {
    final i = passageAt(rows, ms ?? position.value);
    setState(() {
      notesView = false;
      follow = ms == null;
      initial = i < 0 ? (ms == null ? 0 : rows.length) : i;
      selectedPassage = ms == null ? null : initial;
      if (ms != null) expanded.add(i);
    });
  }

  Widget conversation() {
    if (notes.isEmpty) {
      if (loading || error != null) return const SizedBox.shrink();
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.forum_outlined, size: 36),
              const SizedBox(height: 12),
              Text(
                'No notes yet',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              TextButton(
                onPressed: () => write(position.value),
                child: Text('Add a note at ${clock(position.value)}'),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.builder(
      controller: noteScroll,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
      itemCount: notes.length,
      itemBuilder: (_, i) {
        final n = notes[i];
        final row = passageAt(rows, n['seek_ms']);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (n['id'] == n['root'] && row >= 0)
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(8, 8, 2, 0),
                title: Text(
                  '“${rows[row]["text"]}”',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic),
                ),
                trailing: const Icon(Icons.subject),
                subtitle: const Text('View in transcript'),
                onTap: () => transcript(n['seek_ms']),
              ),
            note(n),
          ],
        );
      },
    );
  }

  Future<void> copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) notify(context, 'Copied');
    } catch (_) {
      if (mounted) notify(context, 'Clipboard unavailable');
    }
  }

  Future<void> reportAd(int index) async {
    final revision = transcriptRevision;
    if (revision == null) {
      notify(context, 'Refresh the transcript before reporting.');
      return;
    }
    final choices = reportRange(rows, index);
    if (choices.isEmpty) {
      notify(context, 'Choose a shorter passage.');
      return;
    }
    final int start = choices.first['start'];
    int last = 0;
    final send = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Report an ad'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Starts at ${clock(start)}'),
                Text(
                  choices.first['text'],
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),
                const Text('Last sentence of the ad'),
                DropdownButton<int>(
                  isExpanded: true,
                  value: last,
                  items: [
                    for (var i = 0; i < choices.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          '${clock(choices[i]["end"])}  ${choices[i]["text"]}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (i) {
                    if (i != null) update(() => last = i);
                  },
                ),
                const Text(
                  'The server will check this passage and remove confirmed ads for everyone.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Send report'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || !s.current || send != true) return;
    try {
      final result = await api.request(
        '${api.player}/ad-reports',
        method: 'POST',
        body: {
          'revision': revision,
          'start': start,
          'end': choices[last]['end'],
        },
      );
      if (mounted) {
        notify(
          context,
          result['duplicate'] == true
              ? 'Already reported'
              : 'Ad reported for analysis',
        );
      }
    } catch (e) {
      if (mounted) notify(context, problem(e));
    }
  }

  Future<void> menu(int ms, String text, int index) async {
    final action = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add_comment_outlined),
              title: Text('Add note at ${clock(ms)}'),
              onTap: () => Navigator.pop(ctx, 0),
            ),
            ListTile(
              leading: const Icon(Icons.thumb_up_outlined),
              title: const Text('Share highlight'),
              onTap: () => Navigator.pop(ctx, 1),
            ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('Copy sentence'),
              onTap: () => Navigator.pop(ctx, 2),
            ),
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Report ad'),
              onTap: () => Navigator.pop(ctx, 3),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 0) await write(ms);
    if (action == 1) await mark(ms);
    if (action == 2) await copy(text);
    if (action == 3) await reportAd(index);
  }

  Future<void> mark(int ms) async {
    await s.mark(context, ms);
    if (mounted) await load();
  }

  Widget sentence(int i) {
    final row = rows[i];
    final List times = row['word_starts'];
    final String text = row['text'];
    final words = text.split(' ');
    final yellow =
        index!.marks.containsKey(i) ||
        index!.paragraphs.contains(row['paragraph']);
    final notes = index!.threads[i];
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            TextButton(
              onPressed: () => seek(row['start']),
              child: Text(clock(row['start'])),
            ),
            if (notes != null)
              TextButton.icon(
                icon: Icon(
                  expanded.contains(i)
                      ? Icons.remove_circle_outline
                      : Icons.add_circle_outline,
                ),
                label: Text(
                  '${notes.length} ${notes.length == 1 ? "note" : "notes"}',
                ),
                onPressed: () {
                  setState(() {
                    follow = false;
                    selectedPassage = i;
                    if (!expanded.remove(i)) expanded.add(i);
                  });
                },
              ),
            const Spacer(),
            IconButton(
              tooltip: 'Sentence actions',
              onPressed: () => menu(row['start'], text, i),
              icon: const Icon(Icons.more_horiz),
            ),
          ],
        ),
        ValueListenableBuilder<int>(
          valueListenable: position,
          builder: (_, ms, child) {
            final current = ms >= row['start'] && ms < row['end']
                ? times.lastIndexWhere((t) => t <= ms)
                : -1;
            return Wrap(
              children: [
                for (var w = 0; w < words.length; w++)
                  GestureDetector(
                    onTap: () =>
                        seek(w < times.length ? times[w] : row['start']),
                    onLongPress: () => menu(
                      w < times.length ? times[w] : row['start'],
                      text,
                      i,
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 110),
                      decoration: BoxDecoration(
                        color: yellow
                            ? Colors.amber.withValues(
                                alpha: theme.brightness == Brightness.dark
                                    ? 0.32
                                    : 0.45,
                              )
                            : null,
                        border: Border(
                          bottom: BorderSide(
                            width: 2,
                            color: current == w
                                ? theme.colorScheme.primary
                                : Colors.transparent,
                          ),
                        ),
                      ),
                      child: Text(
                        '${words[w]} ',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          height: 1.55,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget highlight(Json h) {
    final path = '${api.highlights}/${h["id"]}';
    return Row(
      children: [
        const Icon(Icons.thumb_up, size: 17, color: Colors.amber),
        Expanded(
          child: TextButton(
            onPressed: () => seek(h['ms']),
            child: Text('${h["name"]} · ${clock(h["ms"])}'),
          ),
        ),
        if (h['mine'])
          PopupMenuButton<String>(
            tooltip: 'Edit highlight',
            icon: const Icon(Icons.edit_outlined),
            onSelected: (a) {
              if (a == 'move') {
                setState(() => moving = h);
                return;
              }
              edit(
                path,
                patch: a == 'delete'
                    ? null
                    : {'scope': a, 'edited_ms': h['focus_ms']},
              );
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'sentence', child: Text('Sentence')),
              PopupMenuItem(value: 'paragraph', child: Text('Paragraph')),
              PopupMenuItem(value: 'move', child: Text('Move highlight')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
      ],
    );
  }

  Widget note(Json n) {
    final root = n['id'] == n['root'];
    final String text = n['caption'];
    return Card(
      margin: EdgeInsets.fromLTRB(root ? 0 : 20, 6, 0, 0),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    n['club_name'] == null
                        ? n['name']
                        : "${n['name']} · ${n['club_name']}",
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (n['visibility'] == 'private')
                  const Icon(Icons.lock_outline, size: 16),
                TextButton(
                  onPressed: () => seek(n['seek_ms']),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.play_arrow, size: 16),
                      Text(clock(n['seek_ms'])),
                    ],
                  ),
                ),
                if (text.isNotEmpty)
                  IconButton(
                    tooltip: 'Copy comment',
                    onPressed: () => copy(text),
                    icon: const Icon(Icons.copy, size: 18),
                  ),
                if (n['mine'])
                  IconButton(
                    tooltip: 'Delete note',
                    onPressed: () => edit('notes/${n["id"]}'),
                    icon: const Icon(Icons.delete_outline, size: 20),
                  ),
              ],
            ),
            if (text.isNotEmpty) SelectableText(text),
            if (n['size'] > 0)
              _Clip(key: ValueKey(n['id']), note: n, reader: this),
            if (root && n['visibility'] != 'private')
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => write(n['seek_ms'], root: n),
                  icon: const Icon(Icons.reply),
                  label: const Text('Reply'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget item(BuildContext ctx, int i) {
    final footer = i == rows.length;
    if (footer) i = -1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!footer)
          sentence(i)
        else if (rows.isEmpty ||
            index!.threads.containsKey(-1) ||
            index!.marks.containsKey(-1))
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Waiting for transcript · Listen or add notes below'),
          ),
        for (final h in index!.marks[i] ?? <Json>[]) highlight(h),
        if (footer || expanded.contains(i))
          for (final n in index!.threads[i] ?? <Json>[]) note(n),
      ],
    );
  }

  void visit(int i) {
    if (!scroll.isAttached || moving != null) return;
    setState(() {
      follow = false;
      selectedPassage = i;
      expanded.add(i == rows.length ? -1 : i);
    });
    scroll.jumpTo(index: i, alignment: 0.04);
  }

  Widget navigation(PassageIndex passages) {
    final stops = PassageStops(passages, rows.length);
    if (moving != null || (stops.rows.isEmpty && follow)) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder(
      valueListenable: visible.itemPositions,
      builder: (_, items, child) {
        final onScreen = items.where(
          (item) => item.itemTrailingEdge > 0 && item.itemLeadingEdge < 1,
        );
        final top = onScreen.isEmpty
            ? initial
            : onScreen.map((p) => p.index).reduce(math.min);
        final playingRow = passageAt(rows, position.value);
        final anchor =
            selectedPassage ?? (follow && playingRow >= 0 ? playingRow : top);
        final at = stops.rows.indexOf(anchor);
        final before = stops.previous(anchor), after = stops.next(anchor);
        final key = anchor == rows.length ? -1 : anchor;
        final name = passages.threads.containsKey(key)
            ? (passages.marks.containsKey(key) ? 'Moment' : 'Conversation')
            : 'Highlight';
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (stops.rows.isNotEmpty) ...[
              IconButton(
                tooltip: 'Previous moment',
                onPressed: before == null ? null : () => visit(before),
                icon: const Icon(Icons.chevron_left_rounded, size: 30),
              ),
              Expanded(
                child: Text(
                  at < 0
                      ? '${stops.rows.length} marked ${stops.rows.length == 1 ? "passage" : "passages"}'
                      : '$name · ${at + 1} of ${stops.rows.length}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              IconButton(
                tooltip: 'Next moment',
                onPressed: after == null ? null : () => visit(after),
                icon: const Icon(Icons.chevron_right_rounded, size: 30),
              ),
            ],
            if (!follow)
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    follow = true;
                    selectedPassage = null;
                  });
                  jump();
                },
                icon: const Icon(Icons.my_location, size: 18),
                label: const Text('Follow'),
              ),
          ],
        );
      },
    );
  }

  int get durationMs {
    final time = s.loaded
        ? s.audio.playPosition?.valueOrNull?.length.inMilliseconds
        : null;
    if (time != null && time > 0) return time;
    return (s.episode?.episodeDuration ?? 0) * 1000;
  }

  // A scrub while paused stays paused. An unloaded episode is cued locally
  // until Play, so browsing another transcript never replaces the stream.
  Future<void> cue(int ms) async {
    if (!s.current) return;
    final target = ms.clamp(0, math.max(durationMs, 0)).toInt();
    setState(() {
      dragMs = null;
      follow = true;
      selectedPassage = null;
      pendingMs = s.loaded ? null : target;
      position.value = target;
    });
    jump();
    if (s.loaded) await s.seekLoaded(target);
  }

  Widget transport(bool compact) {
    final theme = Theme.of(context);
    final settings = context.read<SettingsBloc>().currentSettings;
    final size = compact ? 52.0 : 72.0;
    Widget skip(bool forward) {
      final seconds = forward
          ? settings.fastForwardInterval
          : settings.rewindInterval;
      return IconButton(
        tooltip: '${forward ? "Forward" : "Back"} $seconds seconds',
        onPressed: starting || durationMs <= 0
            ? null
            : () => cue(position.value + (forward ? 1 : -1) * seconds * 1000),
        icon: SkipIntervalIcon(
          icon: forward
              ? PhosphorIconsRegular.arrowClockwise
              : PhosphorIconsRegular.arrowCounterClockwise,
          seconds: seconds,
          size: compact ? 30 : 38,
        ),
      );
    }

    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, compact ? 0 : 6, 8, compact ? 2 : 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueListenableBuilder<int>(
              valueListenable: position,
              builder: (_, ms, child) {
                final duration = durationMs;
                final shown = dragMs ?? ms;
                return SizedBox(
                  height: compact ? 34 : 48,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      children: [
                        Text(clock(shown), style: theme.textTheme.labelMedium),
                        Expanded(
                          child: Slider(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            max: math.max(duration, 1).toDouble(),
                            value: shown
                                .clamp(0, math.max(duration, 1))
                                .toDouble(),
                            onChanged: duration <= 0 || starting
                                ? null
                                : (v) => setState(() => dragMs = v.round()),
                            onChangeEnd: (v) => cue(v.round()),
                            semanticFormatterCallback: (v) => clock(v.round()),
                          ),
                        ),
                        Text(
                          clock(duration),
                          style: theme.textTheme.labelMedium,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: 'Share highlight',
                  onPressed: () => mark(position.value),
                  icon: const Icon(Icons.thumb_up_outlined),
                ),
                skip(false),
                StreamBuilder(
                  stream: s.audio.playingState,
                  builder: (_, snap) => SizedBox.square(
                    dimension: size,
                    child: Material(
                      color: theme.colorScheme.primary,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: IconButton(
                        color: theme.colorScheme.onPrimary,
                        padding: EdgeInsets.zero,
                        onPressed: starting
                            ? null
                            : () async {
                                if (!s.current) return;
                                if (s.playing) {
                                  await s.audio.pause();
                                } else {
                                  await play(pendingMs);
                                }
                              },
                        tooltip: s.playing ? 'Pause' : 'Play',
                        iconSize: compact ? 34 : 46,
                        icon: Icon(
                          s.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                      ),
                    ),
                  ),
                ),
                skip(true),
                IconButton(
                  tooltip: 'Add note',
                  onPressed: () => write(position.value),
                  icon: const Icon(Icons.add_comment_outlined),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).height;
    final panel = math.max(math.min(screen, 360.0), screen * height);
    final compact = panel < 520 || MediaQuery.sizeOf(context).width < 320;
    return SizedBox(
      height: panel,
      child: ScaffoldMessenger(
        child: Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: (d) => setState(
                    () =>
                        height = (height - d.delta.dy / screen).clamp(.42, .96),
                  ),
                  child: Center(
                    child: Container(
                      width: 48,
                      height: 4,
                      margin: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).dividerColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
                if (s.episode != null && !compact)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Text(
                      s.episode!.episodeTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                Row(
                  children: [
                    const SizedBox(width: 8),
                    if (moving == null) ...[
                      Expanded(
                        child: SegmentedButton<bool>(
                          showSelectedIcon: false,
                          style: SegmentedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          segments: [
                            ButtonSegment(
                              value: true,
                              label: Text(
                                notes.isEmpty
                                    ? 'Notes'
                                    : 'Notes · ${notes.length}',
                              ),
                            ),
                            const ButtonSegment(
                              value: false,
                              label: Text('Transcript'),
                            ),
                          ],
                          selected: {notesView},
                          onSelectionChanged: (v) {
                            if (v.first) {
                              setState(() => notesView = true);
                            } else {
                              transcript();
                            }
                          },
                        ),
                      ),
                    ] else
                      const Expanded(child: Text('Tap a new passage')),
                    if (moving != null)
                      TextButton(
                        onPressed: () => setState(() => moving = null),
                        child: const Text('Cancel'),
                      ),
                    IconButton(
                      tooltip: 'Refresh',
                      onPressed: loading
                          ? null
                          : () {
                              context.read<NoteCounts?>()?.refresh();
                              load();
                            },
                      icon: const Icon(Icons.refresh),
                    ),
                    const CloseButton(),
                  ],
                ),
                if (!notesView && index != null) navigation(index!),
                if (loading) const LinearProgressIndicator(),
                if (!notesView && transcriptError != null)
                  Text(transcriptError!),
                if (error != null) Text(error!),
                Expanded(
                  child: notesView
                      ? conversation()
                      : index == null
                      ? const SizedBox.shrink()
                      : NotificationListener<ScrollUpdateNotification>(
                          onNotification: (n) {
                            if ((follow || selectedPassage != null) &&
                                n.dragDetails != null) {
                              setState(() {
                                follow = false;
                                selectedPassage = null;
                              });
                            }
                            return false;
                          },
                          child: ScrollablePositionedList.builder(
                            itemScrollController: scroll,
                            itemPositionsListener: visible,
                            initialScrollIndex: initial.clamp(0, rows.length),
                            padding: const EdgeInsets.fromLTRB(18, 0, 18, 80),
                            itemCount: rows.length + 1,
                            itemBuilder: item,
                          ),
                        ),
                ),
                transport(compact),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Clip extends StatefulWidget {
  const _Clip({super.key, required this.note, required this.reader});
  final Json note;
  final _ReaderState reader;
  @override
  State<_Clip> createState() => _ClipState();
}

class _ClipState extends State<_Clip> {
  String? text;
  bool failed = false, busy = false;
  Timer? timer;
  File? file;
  String get id => widget.note['id'];
  clips.AudioPlayer get player => widget.reader.voice;
  bool get selected => player.audioSource?.sequence.firstOrNull?.tag == id;
  @override
  void initState() {
    super.initState();
    fetch();
  }

  @override
  void dispose() {
    timer?.cancel();
    final f = file;
    if (f != null) unawaited(remove(f));
    super.dispose();
  }

  Future<void> remove(File f) async {
    if (await f.exists()) await f.delete();
  }

  Future<void> fetch({bool retry = false}) async {
    try {
      final Json data = await widget.reader.api.request(
        'notes/$id/transcript',
        method: retry ? 'PUT' : 'GET',
      );
      if (!mounted) return;
      setState(() {
        text = data['body'];
        failed = data['state'] == 'failed' || data['state'] == 'absent';
      });
      if (data['state'] == 'queued') {
        timer = Timer(const Duration(seconds: 5), fetch);
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> toggle() async {
    final reader = widget.reader;
    final audio = player;
    setState(() => busy = true);
    try {
      if (selected && audio.playing) {
        await audio.pause();
        return;
      }
      if (reader.s.audioPlaying) await reader.s.audio.pause();
      if (!mounted) return;
      if (!selected) {
        await audio.stop();
        if (file == null) {
          final ext = switch (widget.note['mime']) {
            'audio/mp4' || 'audio/x-m4a' => 'm4a',
            'audio/mpeg' => 'mp3',
            _ => widget.note['mime'].toString().split('/').last,
          };
          final tmp = File(
            '${(await getTemporaryDirectory()).path}/${ids.v4()}.$ext',
          );
          try {
            await reader.api.download(id, tmp);
          } catch (_) {
            await remove(tmp);
            rethrow;
          }
          if (!mounted) {
            await remove(tmp);
            return;
          }
          file = tmp;
        }
        if (reader.s.audioPlaying || !reader.s.current) return;
        await audio.setAudioSource(clips.AudioSource.file(file!.path, tag: id));
      }
      if (!mounted || reader.s.audioPlaying || !selected) return;
      if (audio.processingState == clips.ProcessingState.completed) {
        await audio.seek(Duration.zero);
      }
      unawaited(
        audio.play().catchError((Object e) {
          if (mounted) notify(context, 'Audio unavailable');
        }),
      );
    } catch (_) {
      if (mounted) {
        notify(context, 'Unable to play this recording on this device.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          StreamBuilder(
            stream: player.playerStateStream,
            builder: (_, snap) {
              final playing =
                  selected &&
                  player.playing &&
                  player.processingState != clips.ProcessingState.completed;
              return TextButton.icon(
                onPressed: busy ? null : toggle,
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                label: Text(
                  busy
                      ? 'Loading…'
                      : playing
                      ? 'Pause audio'
                      : 'Play audio',
                ),
              );
            },
          ),
          if (text != null)
            IconButton(
              tooltip: 'Copy spoken comment',
              onPressed: () => widget.reader.copy(text!),
              icon: const Icon(Icons.copy, size: 18),
            ),
        ],
      ),
      if (text != null)
        SelectableText(text!)
      else if (failed)
        TextButton(
          onPressed: () => fetch(retry: true),
          child: const Text('Retry transcription'),
        )
      else
        const Text('Transcribing…'),
    ],
  );
}
