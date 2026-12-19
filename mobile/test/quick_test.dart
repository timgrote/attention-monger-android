import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinepods_mobile/aside/broom.dart';
import 'package:pinepods_mobile/aside/quick.dart';

void main() {
  test('an old playback token cannot submit a sweep or note', () async {
    final old = QuickSession('server', 'key', 1, 11);
    final current = QuickSession('server', 'key', 1, 12);
    for (final method in ['quickSave', 'quickSweep', 'quickProfile']) {
      expect(
        await current.handle(MethodCall(method, {'token': old.token})),
        isNull,
      );
    }
  });
  testWidgets('one sweep per tap and animation settles', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Broom(onSweep: () => taps++)),
      ),
    );
    await tester.tap(find.byTooltip('Clean up ad'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    await tester.pumpWidget(const MaterialApp(home: Broom()));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(const SizedBox());
  });
}
