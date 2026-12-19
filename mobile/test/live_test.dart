import 'package:flutter_test/flutter_test.dart';
import 'package:pinepods_mobile/aside/live.dart';
import 'package:pinepods_mobile/aside/update.dart';

void main() {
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
