import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/stats.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/platform/home_widget.dart';
import 'package:nazuna/playback/player.dart';

import '../support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('nazuna/home_widget');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late PlayerController player;
  late List<MethodCall> calls;
  late List<String> waiting;
  late bool needsCover;

  setUp(() {
    final database = memoryDatabase();
    player = PlayerController(
      engine: FakeEngine(),
      library: Library(database, FolderSource('')),
      settings: Settings(),
      stats: PlayStats(database),
      database: database,
    );
    calls = [];
    waiting = [];
    needsCover = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'listen' => waiting,
        'show' => needsCover,
        _ => null,
      };
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> tap(String command) => messenger.handlePlatformMessage(
    channel.name,
    channel.codec.encodeMethodCall(MethodCall(command)),
    null,
  );

  Map<Object?, Object?> shown() =>
      calls.lastWhere((c) => c.method == 'show').arguments as Map;

  test('a tap that started the app plays the queue on', () async {
    await player.playSongs([song('a'), song('b')]);
    await player.pause();
    waiting = ['toggle'];
    await HomeWidget(player).start();
    await pumpEventQueue();
    expect(player.playing, isTrue);
    expect(shown(), containsPair('playing', true));
  });

  test(
    'play and next tapped while the app starts play the next song',
    () async {
      await player.playSongs([song('a'), song('b')]);
      await player.pause();
      waiting = ['toggle', 'next'];
      await HomeWidget(player).start();
      expect(player.song!.title, 'b');
      expect(player.playing, isTrue);
    },
  );

  test('follows the song and obeys its buttons', () async {
    final widget = HomeWidget(player);
    await widget.start();
    expect(shown()['title'], isNull);

    await player.playSongs([song('a'), song('b')]);
    await tap('next');
    expect(shown(), containsPair('title', 'b'));
    await tap('toggle');
    expect(shown(), containsPair('playing', false));
    await tap('previous');
    expect(shown(), containsPair('title', 'a'));

    final before = calls.length;
    player.setVolume(0.5);
    expect(calls, hasLength(before));
  });

  test('sends a cover only when the widget asks for it', () async {
    await HomeWidget(player).start();
    await player.playSongs([song('a')]);
    await pumpEventQueue();
    expect(calls.where((c) => c.method == 'cover'), isEmpty);

    // As when a widget is added while a song plays
    needsCover = true;
    await tap('refresh');
    await pumpEventQueue();
    final cover = calls.singleWhere((c) => c.method == 'cover').arguments;
    expect((cover as Map)['cover'], shown()['cover']);
    expect(cover['colors'], hasLength(2));
  });

  test('keeps a tap on the song until there is a window', () async {
    waiting = ['open'];
    final widget = HomeWidget(player);
    await widget.start();
    await expectLater(widget.opened, emits(null));
  });
}
