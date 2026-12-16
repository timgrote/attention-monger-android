import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinepods_mobile/aside/api.dart';
import 'package:pinepods_mobile/aside/moments.dart';

void main() {
  test('navigate in transcript order and stop once per marked passage', () {
    final rows = <Json>[
      for (var i = 0; i < 7; i++)
        {'start': i * 1000, 'end': (i + 1) * 1000, 'paragraph': i},
    ];
    final index = PassageIndex(
      rows,
      [
        {'seek_ms': 4100},
        {'seek_ms': 4100},
        {'seek_ms': 1100},
        {'seek_ms': 35000},
      ],
      [
        {'focus_ms': 4200, 'ms': 100},
        {'focus_ms': 3100, 'ms': 2200},
      ],
    );
    final stops = PassageStops(index, rows.length);
    expect(stops.rows, [1, 3, 4, 7]);
    expect(stops.previous(1), isNull);
    expect(stops.next(1), 3);
    expect(stops.previous(3), 1);
    expect(stops.next(3), 4);
    expect(stops.previous(6), 4);
    expect(stops.next(7), isNull);
    expect(PassageStops(PassageIndex([], [], []), 0).next(0), isNull);
  });

  final note = <String, dynamic>{'kind': 'note', 'ms': 5000};
  final mark = <String, dynamic>{'kind': 'highlight', 'ms': 8000};
  for (final group in <Rows>[
    [note],
    [mark],
    [note, mark],
  ]) {
    testWidgets('preview before navigating ${group.map((m) => m["kind"])}', (
      tester,
    ) async {
      Json? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  picked = await showModalBottomSheet<Json>(
                    context: context,
                    builder: (_) => MomentPicker(markers: group),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(picked, isNull);
      expect(find.text('View in transcript'), findsNWidgets(group.length));
      expect(
        find.text('2 nearby moments'),
        group.length > 1 ? findsOneWidget : findsNothing,
      );
      if (group.contains(note)) {
        expect(find.text('Conversation · 00:05'), findsOneWidget);
      }
      if (group.contains(mark)) {
        expect(find.text('Highlight · 00:08'), findsOneWidget);
      }
      await tester.tap(find.text(momentTitle(group.last)));
      await tester.pumpAndSettle();
      expect(picked, same(group.last));
    });
  }
}
