import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../platform/platform.dart';
import 'app_scope.dart';
import 'l10n.dart';

/// Keeps the menu of the tray icon in step with the player and the language.
class Tray with WidgetsBindingObserver {
  Tray(this._app, this._platform);

  final App _app;
  final DesktopPlatform _platform;
  List<TrayItem> _shown = const [];

  void start() {
    _platform.onTray = _run;
    WidgetsBinding.instance.addObserver(this);
    _app.player.addListener(_update);
    _app.library.addListener(_update);
    _app.settings.addListener(_update);
    _update();
  }

  @override
  void didChangeLocales(List<Locale>? locales) => _update();

  void _update() {
    final player = _app.player;
    final language = _app.settings.language;
    final l10n = lookupAppLocalizations(
      basicLocaleListResolution(
        language == null
            ? WidgetsBinding.instance.platformDispatcher.locales
            : [localeFromTag(language)],
        supportedLocales,
      ),
    );
    final loaded = player.song != null;
    final items = [
      if (_app.settings.trayIcon) ...[
        (command: TrayCommand.show, label: l10n.showWindow, enabled: true),
        (
          command: TrayCommand.toggle,
          label: player.playing ? l10n.pause : l10n.play,
          enabled: loaded || _app.library.songs.isNotEmpty,
        ),
        (command: TrayCommand.previous, label: l10n.previous, enabled: loaded),
        (
          command: TrayCommand.next,
          label: l10n.next,
          enabled: player.queue.following != null,
        ),
        (command: TrayCommand.quit, label: l10n.quit, enabled: true),
      ],
    ];
    if (listEquals(items, _shown)) return;
    _shown = items;
    _platform.showTray(items);
  }

  void _run(TrayCommand command) => unawaited(switch (command) {
    TrayCommand.show => _platform.raise(),
    TrayCommand.toggle => _app.player.toggle(),
    TrayCommand.previous => _app.player.previous(),
    TrayCommand.next => _app.player.next(),
    TrayCommand.quit => _platform.quit(),
  });
}
