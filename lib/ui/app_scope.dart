import 'package:flutter/widgets.dart';

import '../data/collections.dart';
import '../data/settings.dart';
import '../library/library.dart';
import '../platform/platform.dart';
import '../playback/player.dart';
import 'covers.dart';

/// Everything that lives as long as the app does.
class App {
  App({
    required this.settings,
    required this.collections,
    required this.library,
    required this.player,
    required this.covers,
    required this.platform,
  }) : artwork = ArtworkController(covers, player);

  final Settings settings;
  final Collections collections;
  final Library library;
  final PlayerController player;
  final Covers covers;
  final AppPlatform platform;
  final ArtworkController artwork;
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
