import 'package:flutter/widgets.dart';

import '../data/backup.dart';
import '../data/collections.dart';
import '../data/database.dart';
import '../data/settings.dart';
import '../data/stats.dart';
import '../data/updates.dart';
import '../library/library.dart';
import '../platform/platform.dart';
import '../playback/player.dart';
import 'covers.dart';
import 'lyrics_view.dart';

/// Everything that lives as long as the app does.
class App {
  App({
    required this.settings,
    required this.collections,
    required this.library,
    required this.player,
    required this.covers,
    required this.platform,
    required this.updates,
    required Database database,
  }) : artwork = ArtworkController(covers, player, settings),
       lyrics = LyricsController(player, platform, settings),
       backup = Backup(
         database: database,
         settings: settings,
         library: library,
         collections: collections,
         stats: player.stats,
       );

  final Settings settings;
  final Collections collections;
  final Library library;
  final PlayerController player;
  final Covers covers;
  final AppPlatform platform;
  final Updates updates;
  final ArtworkController artwork;
  final LyricsController lyrics;
  final Backup backup;

  PlayStats get stats => player.stats;
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.app, required super.child});

  final App app;

  @override
  bool updateShouldNotify(AppScope oldWidget) => app != oldWidget.app;
}

extension AppContext on BuildContext {
  App get app => getInheritedWidgetOfExactType<AppScope>()!.app;
}
