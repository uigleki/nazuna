import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'artwork/artwork.dart';
import 'artwork/covers.dart';
import 'data/collections.dart';
import 'data/database.dart';
import 'data/settings.dart';
import 'data/stats.dart';
import 'data/updates.dart';
import 'library/backup.dart';
import 'library/library.dart';
import 'platform/platform.dart';
import 'playback/lyrics_controller.dart';
import 'playback/player.dart';

/// Everything that lives as long as the app does, made in one place and handed to the widgets one by one.
class Dependencies {
  Dependencies({
    required this.settings,
    required this.collections,
    required this.library,
    required this.player,
    required this.stats,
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
         stats: stats,
       );

  final Settings settings;
  final Collections collections;
  final Library library;
  final PlayerController player;
  final PlayStats stats;
  final Covers covers;
  final AppPlatform platform;
  final Updates updates;
  final ArtworkController artwork;
  final LyricsController lyrics;
  final Backup backup;

  /// For the top of the widget tree, where each widget takes only what it uses.
  List<SingleChildWidget> get providers => [
    ChangeNotifierProvider.value(value: settings),
    ChangeNotifierProvider.value(value: collections),
    ChangeNotifierProvider.value(value: library),
    ChangeNotifierProvider.value(value: player),
    ChangeNotifierProvider.value(value: updates),
    ChangeNotifierProvider.value(value: artwork),
    ChangeNotifierProvider.value(value: lyrics),
    ChangeNotifierProvider.value(value: stats),
    Provider.value(value: covers),
    Provider.value(value: platform),
    Provider.value(value: backup),
  ];
}
