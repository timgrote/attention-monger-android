import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../entities/app_settings.dart';
import 'api.dart';

String savingsTime(int seconds) {
  final d = Duration(seconds: seconds);
  return [
    if (d.inHours > 0) '${d.inHours}h',
    if (d.inMinutes % 60 != 0) '${d.inMinutes % 60}m',
    if (seconds == 0 || seconds % 60 != 0) '${seconds % 60}s',
  ].join(' ');
}

/// A single authenticated snapshot for the account, independent of list size.
class AdSavings extends ChangeNotifier with WidgetsBindingObserver {
  AdSavings(Stream<AppSettings> settings, {this.load = _fetch}) {
    WidgetsBinding.instance.addObserver(this);
    _subscription = settings.listen(
      (s) => setAccount(s.pinepodsServer, s.pinepodsApiKey),
    );
  }

  final Future<Json> Function(String, String) load;
  late final StreamSubscription<AppSettings> _subscription;
  String? _server, _key;
  Timer? _timer;
  int _revision = 0;
  Map<String, String> _cuts = const {};
  int? _saved;
  int? get saved => _saved;
  String? cut(int id) => _cuts['$id'];

  static Future<Json> _fetch(String server, String key) async {
    final api = AsideApi(server, key, 0);
    try {
      return await api.request('player/savings') as Json;
    } finally {
      api.close();
    }
  }

  void setAccount(String? server, String? key) {
    if (server == _server && key == _key) return;
    _server = server;
    _key = key;
    _cuts = const {};
    _saved = null;
    notifyListeners();
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
    } else {
      _timer?.cancel();
    }
  }

  Future<void> refresh() async {
    final revision = ++_revision;
    _timer?.cancel();
    final server = _server, key = _key;
    if (server == null || server.isEmpty || key == null || key.isEmpty) return;
    try {
      final data = await load(server, key);
      if (revision != _revision) return;
      final minimum = (data['minimum'] as List? ?? [])
          .map((id) => '$id')
          .toSet();
      final cuts = <String, String>{};
      for (final entry in (data['seconds'] as Json).entries) {
        final value = entry.value;
        if (value is int && value >= 0) {
          cuts[entry.key] =
              '${minimum.contains(entry.key) ? "≥ " : ""}${savingsTime(value)} cut';
        }
      }
      _saved = data['saved'] as int;
      _cuts = cuts;
      notifyListeners();
    } catch (_) {
      // Keep the current account's snapshot if the server is unavailable.
    } finally {
      if (revision == _revision &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _timer = Timer(const Duration(minutes: 1), refresh);
      }
    }
  }

  @override
  void dispose() {
    ++_revision;
    _timer?.cancel();
    _subscription.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

class CutTime extends StatelessWidget {
  const CutTime(this.episodeId, {super.key});
  final int episodeId;

  @override
  Widget build(BuildContext context) {
    final label = context.select<AdSavings?, String?>((s) => s?.cut(episodeId));
    if (label == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Tooltip(
      message: label.startsWith('≥')
          ? 'Minimum cut time. The closing break length is unknown.'
          : 'Time removed from the Clean edition',
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 5,
          children: [
            Icon(Icons.content_cut_rounded, size: 14, color: color),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SavedTime extends StatelessWidget {
  const SavedTime({super.key});

  @override
  Widget build(BuildContext context) {
    final seconds = context.select<AdSavings?, int?>((s) => s?.saved);
    if (seconds == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Tooltip(
      message:
          'Estimated from listening progress across all Clean episodes. Each break counts once.',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Wrap(
          spacing: 7,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(
              Icons.timer_outlined,
              size: 19,
              color: theme.colorScheme.primary,
            ),
            Text('Ad time saved', style: theme.textTheme.bodyMedium),
            Text(
              savingsTime(seconds),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
