import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';

void main() {
  test('a folder follows the nearest one that was set', () async {
    final settings = Settings();
    settings.setFolderIncluded('/s/anime', false);
    expect(settings.includesFolder('/s/anime/new/CDs'), isFalse);
    expect(settings.includesFolder('/s/anime2'), isTrue);
    settings.setFolderIncluded('/s/anime/ost', true);
    expect(settings.includesFolder('/s/anime/ost/1'), isTrue);
    expect(settings.includesFolder('/s/anime'), isFalse);
    await settings.settled;
    final again = Settings();
    await again.load();
    expect(again.includesFolder('/s/anime/ost'), isTrue);
    expect(again.includesFolder('/s/anime/other'), isFalse);
    again.setFolderIncluded('/s', true);
    expect(again.includesFolder('/s/anime/other'), isTrue);
  });

  test('what belongs to this device is not taken to another', () async {
    final settings = Settings()
      ..volume = 0
      ..unmuted = 0.25
      ..tagsRead = 7;
    await settings.settled;
    final again = Settings();
    await again.load();
    expect((again.unmuted, again.tagsRead), (0.25, 7));
    expect(again.portable.keys, isNot(contains('unmuted')));
    expect(again.portable.keys, isNot(contains('tagsRead')));
  });

  test('the floating lyrics settings survive a restart', () async {
    final settings = Settings()
      ..floatingLyrics = true
      ..floatingLocked = true
      ..floatingPosition = (1, 0.25)
      ..floatingSize = 26
      ..floatingColor = 0xFFFFE082;
    await settings.settled;
    final again = Settings();
    await again.load();
    expect(again.floatingLyrics, isTrue);
    expect(again.floatingLocked, isTrue);
    expect(again.floatingPosition, (1.0, 0.25));
    expect(again.floatingSize, 26);
    expect(again.floatingColor, 0xFFFFE082);
    again.floatingColor = null;
    await again.settled;
    final following = Settings();
    await following.load();
    expect(following.floatingColor, isNull);
  });
}
