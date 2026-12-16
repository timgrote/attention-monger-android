import 'package:flutter/material.dart';
import 'api.dart';

class PodcastClubs extends StatefulWidget {
  const PodcastClubs({super.key, required this.api});
  final AsideApi api;
  @override
  State<PodcastClubs> createState() => _PodcastClubsState();
}

class _PodcastClubsState extends State<PodcastClubs> {
  Json? profile;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    widget.api.close();
    super.dispose();
  }

  Future<void> refresh([String? path, String? method, Json? body]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (path != null) {
        await widget.api.request(path, method: method!, body: body);
      }
      final result = await widget.api.request('settings');
      if (mounted) setState(() => profile = result);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Could not update clubs. Check the listener tag and refresh.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> prompt(String title, String field, String path) async {
    String value = '';
    final input = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          autofocus: true,
          maxLength: field == 'name' ? 48 : 100,
          decoration: InputDecoration(
            labelText: field == 'name'
                ? 'Club name'
                : 'Listener tag, e.g. Mark#3',
          ),
          onChanged: (v) => value = v.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, value),
            child: Text(title),
          ),
        ],
      ),
    );
    if (mounted && input != null && input.isNotEmpty) {
      await refresh(path, 'POST', {field: input});
    }
  }

  Future<void> remove(String label, String path) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$label?'),
        content: const Text(
          'Leaving or removal ends access to the entire club history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await refresh(path, 'DELETE');
  }

  Widget clubCard(Json club) {
    final path = "clubs/${club['id']}";
    final uid = profile!['uid'];
    final owner = club['owner'] == uid;
    final joined = club['accepted'] == 1;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(club['name'], style: Theme.of(context).textTheme.titleLarge),
            for (final person in club['members'])
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(person['tag']),
                subtitle: Text(
                  person['uid'] == club['owner']
                      ? 'Owner'
                      : person['accepted'] == 1
                      ? 'Member'
                      : 'Invited',
                ),
                trailing: owner && person['uid'] != uid
                    ? IconButton(
                        icon: const Icon(Icons.person_remove_outlined),
                        tooltip: 'Remove',
                        onPressed: () => remove(
                          "Remove ${person['tag']}",
                          "$path/members/${person['uid']}",
                        ),
                      )
                    : null,
              ),
            if (owner)
              TextButton(
                onPressed: () =>
                    prompt('Invite listener', 'tag', '$path/members'),
                child: const Text('Invite listener'),
              ),
            if (!joined)
              FilledButton(
                onPressed: () => refresh('$path/membership', 'PUT'),
                child: const Text('Join club'),
              ),
            if (!owner)
              TextButton(
                onPressed: () => remove(
                  joined ? 'Leave club' : 'Decline',
                  '$path/members/$uid',
                ),
                child: Text(joined ? 'Leave club' : 'Decline'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Podcast clubs'),
      actions: [
        IconButton(
          onPressed: () => refresh(),
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
        ),
      ],
    ),
    body: SafeArea(
      child: AbsorbPointer(
        absorbing: busy,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (error != null) Text(error!),
            if (profile != null) ...[
              SelectableText("Your listener tag is ${profile!['tag']}"),
              const SizedBox(height: 10),
              const Text(
                'Share your tag with a club owner to get invited. Members can read all past and future club notes.',
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => prompt('Create club', 'name', 'clubs'),
                child: const Text('Create club'),
              ),
              for (final club in profile!['clubs'] ?? []) clubCard(club),
            ],
          ],
        ),
      ),
    ),
  );
}
