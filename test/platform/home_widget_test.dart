import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/platform/home_widget.dart';
import 'package:nazuna/playback/player.dart';

import '../support/data.dart';
import '../support/fakes.dart';
import '../support/songs.dart';

void main() {
  late FakeChannel channel;
  late PlayerController player;

  /// What was tapped before the app listened.
  late List<String> waiting;
  late bool needsCover;

  setUp(() async {
    waiting = [];
    needsCover = false;
    channel = FakeChannel(
      'nazuna/home_widget',
      (call) => switch (call.method) {
        'listen' => waiting,
        'show' => needsCover,
        _ => null,
      },
    );
    final database = memoryDatabase();
    player = PlayerController(
      engine: FakeEngine(),
      library: Library(database, FolderSource('')),
      settings: Settings(),
      stats: PlayStats(database),
      database: database,
    );
    addTearDown(player.dispose);
    await player.playSongs([song('a'), song('b')]);
  });

  Map<Object?, Object?> shown() => channel.last('show')! as Map;

  test('shows that nothing is loaded', () async {
    player
      ..removeFromQueue(0)
      ..removeFromQueue(0);
    await HomeWidget(player).start();
    expect(shown(), containsPair('title', null));
  });

  test('shows the song playing', () async {
    await HomeWidget(player).start();
    expect(
      shown(),
      allOf(containsPair('title', 'a'), containsPair('playing', true)),
    );
  });

  test('is told nothing of what it does not show', () async {
    await HomeWidget(player).start();
    final before = channel.calls.length;
    player.setVolume(0.5);
    await pumpEventQueue();
    expect(channel.calls, hasLength(before));
  });

  for (final (button, expected) in [
    ('next', containsPair('title', 'b')),
    ('previous', containsPair('title', 'a')),
    ('toggle', containsPair('playing', false)),
  ]) {
    test('follows its button for $button', () async {
      await HomeWidget(player).start();
      if (button == 'previous') await player.next();
      await channel.receive(button);
      expect(shown(), expected);
    });
  }

  group('what was tapped before the app ran', () {
    setUp(() => player.pause());

    test('plays the queue on', () async {
      waiting = ['toggle'];
      await HomeWidget(player).start();
      expect(player.playing, isTrue);
    });

    test('plays the next song, in whichever order', () async {
      waiting = ['toggle', 'next'];
      await HomeWidget(player).start();
      expect(player.song!.title, 'b');
      expect(player.playing, isTrue);
    });

    test('opens the player once there is a window', () async {
      waiting = ['open'];
      final widget = HomeWidget(player);
      await widget.start();
      await expectLater(widget.opened, emits(null));
    });
  });

  group('the cover', () {
    test('is not sent unasked', () async {
      await HomeWidget(player).start();
      await pumpEventQueue();
      expect(channel.last('cover'), isNull);
    });

    test('is sent when the widget lacks it', () async {
      await HomeWidget(player).start();
      // As when a widget is added while a song plays
      needsCover = true;
      await channel.receive('refresh');
      await pumpEventQueue();
      expect(
        channel.last('cover'),
        allOf(
          containsPair('cover', shown()['cover']),
          containsPair('missing', true),
          containsPair('colors', hasLength(2)),
        ),
      );
    });
  });
}
