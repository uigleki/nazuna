import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'artwork/covers.dart';
import 'data/collections.dart';
import 'data/database.dart';
import 'data/settings.dart';
import 'data/settings_store.dart';
import 'data/stats.dart';
import 'data/updates.dart';
import 'dependencies.dart';
import 'library/library.dart';
import 'library/tagged_song.dart';
import 'platform/floating_lyrics.dart';
import 'platform/home_widget.dart';
import 'platform/media_session.dart';
import 'platform/platform.dart';
import 'playback/analyzer.dart';
import 'playback/engine.dart';
import 'playback/player.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';
import 'ui/tray.dart';
import 'ui/unreadable_data.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  final cacheDir = (await getApplicationCacheDirectory()).path;
  final database = Database.open();
  final dataDir = (await getApplicationSupportDirectory()).path;
  final settings = Settings(
    Platform.isAndroid
        ? null
        : SettingsFile(p.join(dataDir, 'shared_preferences.json')),
  );
  final collections = Collections(database);
  final stats = PlayStats(database);
  Object? unreadable;
  await Future.wait([
    settings.load(),
    Future.wait([collections.load(), stats.load()])
        .then<void>((_) {}, onError: (Object e) => unreadable = e),
    findFallbackFont(),
  ]);
  if (unreadable case final error?) {
    debugPrint('Could not open the data: $error');
    return _askToStartOver(arguments, settings, database, error);
  }

  final platform = await AppPlatform.current(settings);
  switch (platform) {
    case AndroidPlatform():
      await platform.followAppLanguage();
      unawaited(platform.takeOpened());
    case DesktopPlatform():
      if (arguments.isNotEmpty) platform.open(arguments);
  }
  if (settings.tagsRead != tagsVersion) {
    await database.forgetTags();
    settings.tagsRead = tagsVersion;
  }
  final library = Library(database, platform);
  void followShortest() =>
      library.shortest = Duration(seconds: settings.shortest);
  followShortest();
  settings.addListener(followShortest);
  final analyzer = Analyzer(p.join(cacheDir, 'analysis'));
  final covers = Covers(database, cacheDir);
  library.addListener(() => covers.findSeeds(library.songs));
  unawaited(database.audioIds.then(analyzer.trim));
  unawaited(database.covers.then(covers.trim));
  final engine = await MpvEngine.create();
  final player = PlayerController(
    engine: engine,
    library: library,
    settings: settings,
    stats: stats,
    database: database,
    analyzer: analyzer,
  );
  final dependencies = Dependencies(
    settings: settings,
    collections: collections,
    library: library,
    player: player,
    stats: stats,
    covers: covers,
    platform: platform,
    updates: Updates(),
    database: database,
  );

  if (platform is DesktopPlatform) {
    platform.beforeQuit = () async {
      await player.flush();
      await engine.dispose();
      await settings.settled;
      await database.close();
    };
    Tray(platform, player, library, settings).start();
  }
  SystemMediaSession(engine.player, player, collections).start();
  if (platform is AndroidPlatform) {
    platform.floatingLyrics = FloatingLyrics(
      settings,
      player,
      dependencies.lyrics,
      dependencies.artwork,
    )..start();
    platform.homeWidget = HomeWidget(player);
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
    if (platform is AndroidPlatform) unawaited(platform.homeWidget.start());
    platform.opened.listen(player.open);
  }());

  runApp(
    MultiProvider(providers: dependencies.providers, child: const NazunaApp()),
  );
}

Future<void> _askToStartOver(
  List<String> arguments,
  Settings settings,
  Database database,
  Object error,
) async {
  // Lets the window close, for good whatever the settings say, as there is no tray icon to bring it back
  await AppPlatform.current(Settings());
  final file = await Database.file;
  runApp(
    ChangeNotifierProvider.value(
      value: settings,
      child: AppFrame(
        home: UnreadableData(
          // Starting again may fail as well, and the buttons work once
          key: UniqueKey(),
          error: error,
          isNewer: database.isNewer,
          folder: file.parent.path,
          setAside: () async {
            await database.close();
            await Database.setAside(file);
          },
          restart: () async {
            await database.close();
            await main(arguments);
          },
        ),
      ),
    ),
  );
}
