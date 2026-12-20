import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'data/collections.dart';
import 'data/settings.dart';
import 'data/stats.dart';
import 'data/store.dart';
import 'library/library.dart';
import 'platform/floating_lyrics.dart';
import 'platform/media_session.dart';
import 'platform/platform.dart';
import 'playback/analyzer.dart';
import 'playback/engine.dart';
import 'playback/player.dart';
import 'ui/app_scope.dart';
import 'ui/covers.dart';
import 'ui/shell.dart';
import 'ui/tray.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dataDir = (await getApplicationSupportDirectory()).path;
  final cacheDir = (await getApplicationCacheDirectory()).path;
  JsonFile data(String name) => JsonFile(p.join(dataDir, name));

  final settingsFile = data('settings.json');
  final collectionsFile = data('collections.json');
  final addedFile = data('added.json');
  final settings = Settings(settingsFile);
  final collections = Collections(collectionsFile);
  final stats = PlayStats(data('stats.json'));
  await Future.wait([settings.load(), collections.load(), stats.load()]);

  final platform = await AppPlatform.current(settings);
  if (platform is AndroidPlatform) await platform.followAppLanguage();
  final library = Library(
    JsonFile(p.join(cacheDir, 'library.json')),
    addedFile,
    platform,
  );
  void followShortest() =>
      library.shortest = Duration(seconds: settings.shortest);
  followShortest();
  settings.addListener(followShortest);
  library.addListener(() {
    if (library.ready && !library.scanning) collections.follow(library.resolve);
  });
  final engine = await MpvEngine.create();
  final player = PlayerController(
    engine: engine,
    library: library,
    settings: settings,
    stats: stats,
    queueFile: data('queue.json'),
    positionFile: data('position.json'),
    analyzer: Analyzer(p.join(cacheDir, 'analysis')),
  );
  final app = App(
    settings: settings,
    collections: collections,
    library: library,
    player: player,
    covers: Covers(cacheDir),
    platform: platform,
  );

  if (platform is DesktopPlatform) {
    platform
      ..staysWhenClosed = (() =>
          !settings.quitOnClose && (player.playing || platform.hasTray))
      ..beforeQuit = () async {
        await player.flush();
        await settingsFile.settled;
        await collectionsFile.settled;
        await addedFile.settled;
      };
    player.addListener(() {
      // Without a window or a tray icon, the end of the queue is the end of the program.
      if (platform.hidden && player.finished && !platform.hasTray) {
        platform.quit();
      }
    });
    platform.onTrayLost = () {
      if (platform.hidden && !player.playing) platform.quit();
    };
    Tray(app, platform).start();
  }
  SystemMediaSession(engine.player, player, collections).start();
  if (platform is AndroidPlatform) {
    platform.floatingLyrics = FloatingLyrics(settings, player, app.lyrics)
      ..start();
  }

  unawaited(() async {
    // The cached library is enough to restore the queue, without waiting for the scan.
    final cached = Completer<void>();
    void onReady() {
      if (library.ready && !cached.isCompleted) cached.complete();
    }

    library.addListener(onReady);
    unawaited(library.start());
    await cached.future;
    library.removeListener(onReady);
    await player.restore();
  }());

  runApp(NazunaApp(app: app));
}
