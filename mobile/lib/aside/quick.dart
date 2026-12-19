import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../entities/app_settings.dart';
import 'api.dart';

const quickChannel = MethodChannel('com.pinepods/audio_player');

String quickKey(String server, int uid) => 'cleanroom.$server.$uid';

/// Bound to one playback session. A delayed command must never apply to the next
/// episode or a newly signed-in listener.
class QuickSession {
  QuickSession(this.server, this.key, this.uid, this.episode);
  final String server, key;
  final int uid, episode;
  final token = ids.v4();
  String? revision;

  Future<Json?> handle(MethodCall call) async {
    final args = call.arguments as Map;
    if (args['token'] != token) return null;
    final api = AsideApi(server, key, episode);
    try {
      if (call.method == 'quickSweep') {
        await api
            .request(
              '${api.player}/sweep',
              method: 'POST',
              body: {
                'ms': args['ms'],
                if (revision != null) 'revision': revision,
              },
            )
            .timeout(const Duration(seconds: 10));
        return {'ok': true};
      }
      final profile =
          await api.request(api.player).timeout(const Duration(seconds: 8))
              as Json;
      if (profile['uid'] != uid || profile['revision'] == null) return null;
      revision ??= profile['revision'];
      if (revision != profile['revision']) return null;
      if (call.method == 'quickSave') {
        await api
            .request(
              'notes/${args["id"]}',
              method: 'PUT',
              body: {
                'episode': profile['episode'],
                'edited_ms': args['ms'],
                'size': 0,
                'caption': args['text'],
                'mime': 'text/plain',
                'visibility': args['visibility'],
                'revision': revision,
              },
            )
            .timeout(const Duration(seconds: 12));
        return {'ok': true};
      }
      final prefs = await SharedPreferences.getInstance();
      final id = quickKey(server, uid);
      return {
        'visibility': profile['visibility'],
        'allow': prefs.getBool('$id.shareLocked') ?? false,
        'skip': prefs.getInt('$id.skip') ?? 30,
        'sound': prefs.getString('$id.sound') ?? 'off',
        'breaks': profile['breaks'] ?? [],
      };
    } catch (_) {
      return null;
    } finally {
      api.close();
    }
  }
}

class QuickSettings extends StatefulWidget {
  const QuickSettings(this.settings, {super.key});
  final AppSettings settings;
  @override
  State<QuickSettings> createState() => _QuickSettingsState();
}

class _QuickSettingsState extends State<QuickSettings> {
  late final api = AsideApi(
    widget.settings.pinepodsServer!,
    widget.settings.pinepodsApiKey!,
    0,
  );
  late final id = quickKey(
    widget.settings.pinepodsServer!,
    widget.settings.pinepodsUserId!,
  );
  late SharedPreferences prefs;
  bool? shared;
  bool failed = false;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      prefs = await SharedPreferences.getInstance();
      final data = await api.request('settings');
      if (mounted) setState(() => shared = data['visibility'] == 'public');
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    api.close();
    super.dispose();
  }

  Future<void> update(Future<void> Function() action) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await action();
      if (Platform.isAndroid) {
        try {
          await quickChannel.invokeMethod('reloadCleanroom');
        } on PlatformException {
          /* Player idle. */
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the setting.')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notes & ad cleanup')),
    body: shared == null
        ? Center(
            child: failed
                ? TextButton(
                    onPressed: load,
                    child: const Text('Retry loading settings'),
                  )
                : const CircularProgressIndicator(),
          )
        : AbsorbPointer(
            absorbing: saving,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Who sees new notes?',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.people_outline),
                      label: Text('Everyone'),
                    ),
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.person_outline),
                      label: Text('Only me'),
                    ),
                  ],
                  selected: {shared!},
                  onSelectionChanged: (v) => update(() async {
                    await api.request(
                      'settings',
                      method: 'PUT',
                      body: {'visibility': v.single ? 'public' : 'private'},
                    );
                    shared = v.single;
                  }),
                ),
                const SizedBox(height: 10),
                Text(
                  shared!
                      ? 'Everyone on this server can read and reply.'
                      : 'Only you can see new notes.',
                ),
                if (Platform.isAndroid) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Allow sharing while locked'),
                    subtitle: const Text(
                      'Anyone holding your locked phone could post a note as you. Off keeps lock-screen notes private.',
                    ),
                    value: prefs.getBool('$id.shareLocked') ?? false,
                    onChanged: (v) => update(() async {
                      await prefs.setBool('$id.shareLocked', v);
                    }),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Quick note notifications'),
                    subtitle: const Text(
                      'Allow a tap-to-write notification if Android blocks the pencil from opening directly.',
                    ),
                    trailing: const Icon(Icons.notifications_outlined),
                    onTap: () async {
                      final status = await Permission.notification.request();
                      if (status.isPermanentlyDenied) {
                        await openAppSettings();
                      }
                    },
                  ),
                ],
                const Divider(),
                const Text('When I tap the broom'),
                DropdownButton<int>(
                  isExpanded: true,
                  value: prefs.getInt('$id.skip') ?? 30,
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('Report only')),
                    DropdownMenuItem(
                      value: 10,
                      child: Text('Report and skip 10 seconds'),
                    ),
                    DropdownMenuItem(
                      value: 30,
                      child: Text('Report and skip 30 seconds'),
                    ),
                  ],
                  onChanged: (v) => update(() async {
                    if (v != null) await prefs.setInt('$id.skip', v);
                  }),
                ),
                if (Platform.isAndroid) ...[
                  const SizedBox(height: 16),
                  const Text('Breathing Room'),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: prefs.getString('$id.sound') ?? 'off',
                    items: const [
                      DropdownMenuItem(
                        value: 'off',
                        child: Text('Seamless · No sound'),
                      ),
                      DropdownMenuItem(
                        value: 'chime',
                        child: Text('Gentle chime'),
                      ),
                      DropdownMenuItem(
                        value: 'breathe',
                        child: Text('Breeze and bell'),
                      ),
                    ],
                    onChanged: (v) => update(() async {
                      if (v != null) await prefs.setString('$id.sound', v);
                    }),
                  ),
                  const Text(
                    'Pause briefly at removed breaks in Clean episodes on this phone.',
                  ),
                ],
              ],
            ),
          ),
  );
}
