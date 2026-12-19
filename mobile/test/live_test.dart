import 'package:flutter_test/flutter_test.dart';
import 'package:pinepods_mobile/aside/live.dart';
import 'package:pinepods_mobile/aside/api.dart';
import 'package:pinepods_mobile/aside/update.dart';

void main() {
  test('report choices stop at a missing transcript or five minutes', () {
    final rows = [
      {'start': 0, 'end': 3000},
      {'start': 3100, 'end': 5000},
      {'start': 18000, 'end': 30000},
      {'start': 31000, 'end': 319000},
    ];
    expect(reportRange(rows, 0), rows.take(2));
    expect(reportRange(rows, 2), [rows[2]]);
  });
  test('only require an update Play can deliver to this device', () {
    expect(requiresUpgrade(5, 8, 0), isFalse);
    expect(requiresUpgrade(5, 8, 5), isFalse);
    expect(requiresUpgrade(5, 8, 8), isTrue);
    expect(requiresUpgrade(5, 8, 9), isFalse);
  });
  test('a live stream stays on the signed-in server', () {
    final path = 'live/stream-${"a" * 48}/index.m3u8';
    expect(
      liveUri('https://pods.example/', path).toString(),
      'https://pods.example/aside-api/v1/$path',
    );
    for (final bad in [
      'https://other.example/$path',
      '../$path',
      '$path?key=x',
      'live/stream-x/index.m3u8',
    ]) {
      expect(() => liveUri('https://pods.example', bad), throwsFormatException);
    }
  });
}
