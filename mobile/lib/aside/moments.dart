import 'package:flutter/material.dart';
import 'api.dart';

String momentTitle(Json marker) =>
    '${marker['kind'] == 'note' ? 'Conversation' : 'Highlight'} · ${clock(marker['ms'])}';

/// The number on a stack counts timeline entries, independent of reply counts.
class MomentPicker extends StatelessWidget {
  const MomentPicker({super.key, required this.markers});
  final Rows markers;

  @override
  Widget build(BuildContext context) {
    final stacked = markers.length > 1;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
        shrinkWrap: true,
        children: [
          if (stacked)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                '${markers.length} nearby moments',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          for (final m in markers)
            ListTile(
              leading: m['kind'] == 'note'
                  ? Icon(
                      Icons.forum_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : const Icon(Icons.thumb_up_rounded, color: Colors.amber),
              title: Text(momentTitle(m)),
              subtitle: const Text('View in transcript'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(context, m),
            ),
        ],
      ),
    );
  }
}

/// A sentence may have several threads, highlights and replies. Visit it once.
class PassageStops {
  PassageStops(PassageIndex index, int length)
    : rows = {
        ...index.threads.keys,
        ...index.marks.keys,
      }.map((i) => i < 0 ? length : i).toList()..sort();
  final List<int> rows;
  int? previous(int anchor) =>
      rows.reversed.where((i) => i < anchor).firstOrNull;
  int? next(int anchor) => rows.where((i) => i > anchor).firstOrNull;
}
