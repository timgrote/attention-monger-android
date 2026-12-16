import 'dart:async';
import 'package:flutter/material.dart';
import '../entities/app_settings.dart';
import 'api.dart';

/// Share one request across the library, home page and episode details.
class NoteCounts extends ChangeNotifier with WidgetsBindingObserver {
  NoteCounts(Stream<AppSettings> settings, {this.load = _fetch}) {
    WidgetsBinding.instance.addObserver(this);
    _subscription = settings.listen(
      (settings) =>
          setAccount(settings.pinepodsServer, settings.pinepodsApiKey),
    );
  }
  final Future<Json> Function(String server, String key) load;
  static Future<Json> _fetch(String server, String key) async {
    final api = AsideApi(server, key, 0);
    try {
      return await api.request('player/note-counts') as Json;
    } finally {
      api.close();
    }
  }

  late final StreamSubscription<AppSettings> _subscription;
  String? _server, _key;
  Map<String, dynamic> _counts = const {};
  int _revision = 0;
  int? forEpisode(int id) => _counts[id.toString()] as int?;

  void setAccount(String? server, String? key) {
    if (server == _server && key == _key) return;
    _server = server;
    _key = key;
    _counts = const {};
    notifyListeners();
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh() async {
    final revision = ++_revision;
    final server = _server, key = _key;
    if (server == null || key == null || key.isEmpty || server.isEmpty) return;
    try {
      final counts = await load(server, key);
      if (revision != _revision) return;
      _counts = counts;
      notifyListeners();
    } catch (_) {
      // Keep the last count for this account while offline.
    }
  }

  @override
  void dispose() {
    ++_revision;
    WidgetsBinding.instance.removeObserver(this);
    _subscription.cancel();
    super.dispose();
  }
}
