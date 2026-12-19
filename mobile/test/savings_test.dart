import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinepods_mobile/aside/savings.dart';
import 'package:provider/provider.dart';

void main() {
  test('keeps seconds without rounding and shows hours for long totals', () {
    expect(savingsTime(0), '0s');
    expect(savingsTime(582), '9m 42s');
    expect(savingsTime(3600), '1h');
    expect(savingsTime(3758), '1h 2m 38s');
  });

  testWidgets(
    'cards share the personal snapshot and distinguish zero, minimum and unknown',
    (tester) async {
      var calls = 0;
      final service = AdSavings(
        const Stream.empty(),
        load: (server, key) async {
          calls++;
          return {
            'saved': 537,
            'seconds': {'1': 582, '2': 0, '3': 427},
            'minimum': ['3'],
          };
        },
      );

      service.setAccount('https://example.org', 'a');
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: service,
          child: const MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 200,
                child: Column(
                  children: [
                    SavedTime(),
                    CutTime(1),
                    CutTime(2),
                    CutTime(3),
                    CutTime(4),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('8m 57s'), findsOneWidget);
      expect(find.text('9m 42s cut'), findsOneWidget);
      expect(find.text('0s cut'), findsOneWidget);
      expect(find.text('≥ 7m 7s cut'), findsOneWidget);
      expect(find.byIcon(Icons.content_cut_rounded), findsNWidgets(3));
      service.setAccount(null, null);
      await tester.pump();
      expect(find.text('8m 57s'), findsNothing);
      expect(find.byIcon(Icons.content_cut_rounded), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      service.dispose();
    },
  );

  testWidgets('late response cannot leak savings across accounts', (
    tester,
  ) async {
    final first = Completer<Map<String, dynamic>>();
    var offline = false;
    final service = AdSavings(
      const Stream.empty(),
      load: (server, key) async {
        if (key == 'a') return first.future;
        if (offline) throw Exception('offline');
        return {
          'saved': 25,
          'seconds': {'1': 3},
        };
      },
    );

    service.setAccount('https://example.org', 'a');
    service.setAccount('https://example.org', 'b');
    await tester.pump();
    first.complete({
      'saved': 300,
      'seconds': {'1': 100},
    });
    await tester.pump();
    expect(service.saved, 25);
    offline = true;
    await service.refresh();
    expect(service.cut(1), '3s cut');
    service.dispose();
  });
}
