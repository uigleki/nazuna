import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/artwork/artwork.dart';
import 'package:nazuna/artwork/covers.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/platform/floating_lyrics.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/playback/lyrics_controller.dart';
import 'package:nazuna/playback/player.dart';

import '../support/data.dart';
import '../support/fakes.dart';
import '../support/songs.dart';

void main() {
  group('the window', () {
    late FakeChannel channel;
    late Settings settings;
    late PlayerController player;
    late FloatingLyrics floating;

    /// Whether the user lets the app draw over others.
    late bool granted;

    setUp(() async {
      granted = true;
      channel = FakeChannel(
        'nazuna/floating_lyrics',
        (call) => call.method == 'askOverlay' ? granted : null,
      );
      settings = Settings();
      final database = memoryDatabase();
      player = PlayerController(
        engine: FakeEngine(),
        library: Library(database, FolderSource('')),
        settings: settings,
        stats: PlayStats(database),
        database: database,
      );
      addTearDown(player.dispose);
      final lyrics = LyricsController(
        player,
        DesktopPlatform(settings, ''),
        settings,
      );
      addTearDown(lyrics.dispose);
      final artwork = ArtworkController(
        Covers(database, temporaryFolder().path),
        player,
        settings,
      );
      addTearDown(artwork.dispose);
      floating = FloatingLyrics(settings, player, lyrics, artwork)..start();
      await player.playSongs([song('a'), song('b')]);
      await pumpEventQueue();
    });

    test('opens once the user lets it', () async {
      await floating.turnOn();
      expect(channel.last('configure'), containsPair('on', true));
    });

    test('stays closed when the user does not let it', () async {
      granted = false;
      await floating.turnOn();
      expect(settings.floatingLyrics, isFalse);
    });

    test('looks as the settings say', () async {
      settings
        ..floatingSize = 26
        ..floatingColor = 0xFFFFE082;
      expect(
        channel.last('configure'),
        allOf(containsPair('size', 26.0), containsPair('color', 0xFFFFE082)),
      );
    });

    test('is not told twice of the same settings', () async {
      final before = channel.calls.length;
      settings.pureBlack = true;
      expect(channel.calls, hasLength(before));
    });

    test('names the song playing', () {
      expect(channel.last('lyrics'), containsPair('title', 'a'));
    });

    test('stops with the music', () async {
      await player.pause();
      expect(channel.last('playback'), containsPair('playing', false));
    });

    test('follows a seek, however short', () async {
      const to = Duration(milliseconds: 100);
      await player.pause();
      await player.seek(to);
      await pumpEventQueue();
      expect(
        channel.last('playback'),
        containsPair('position', to.inMilliseconds),
      );
    });

    test('keeps where it was moved to, and that it was locked', () async {
      await channel.receive('moved', {'x': 1, 'y': 0.25});
      await channel.receive('locked', {'value': true});
      expect(settings.floatingPosition, (1.0, 0.25));
      expect(settings.floatingLocked, isTrue);
    });

    test('closes for good', () async {
      await floating.turnOn();
      await channel.receive('closed');
      expect(settings.floatingLyrics, isFalse);
    });

    test('controls the music', () async {
      await channel.receive('next');
      expect(player.song!.title, 'b');
      await channel.receive('previous');
      expect(player.song!.title, 'a');
      await channel.receive('toggle');
      expect(player.playing, isFalse);
    });
  });

  group('what the window shows', () {
    List<Object?> lines(String lyrics) =>
        floatingLyricsMessage(song('x'), Lyrics.parse(lyrics))!['lines']!
            as List;

    test('is nothing when nothing is loaded', () {
      expect(floatingLyricsMessage(null, null), isNull);
    });

    test('is each line with its time, and its translation', () {
      expect(lines('[00:01.00]a\n[00:01.00]A\n[00:02.50]b'), [
        [1000, 'a\nA'],
        [2500, 'b'],
      ]);
    });

    test('is also when each word starts, where that is known', () {
      expect(lines('[00:01.00]a<00:01.50>b<00:02.00>'), [
        [1000, 'ab', 1000, 0, 1500, 1, 2000, 2],
      ]);
    });

    test('is only the song for lyrics without times', () {
      expect(lines('a\nb'), isEmpty);
    });

    test('is the song with its artist', () {
      final message = floatingLyricsMessage(song('x', artist: 'A'), null)!;
      expect(message['title'], 'x - A');
    });
  });
}
