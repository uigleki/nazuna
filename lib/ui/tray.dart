import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../data/settings.dart';
import '../library/library.dart';
import '../platform/platform.dart';
import '../playback/player.dart';
import 'l10n.dart';

/// Keeps the menu of the tray icon in step with the player and the language.
class Tray with WidgetsBindingObserver {
  Tray(this._platform, this._player, this._library, this._settings);

  final DesktopPlatform _platform;
  final PlayerController _player;
  final Library _library;
  final Settings _settings;
  List<TrayItem> _shown = const [];

  void start() {
    _platform.onTray = _run;
    WidgetsBinding.instance.addObserver(this);
    _player.addListener(_update);
    _library.addListener(_update);
    _settings.addListener(_update);
    _update();
  }

  @override
  void didChangeLocales(List<Locale>? locales) => _update();

  void _update() {
    final language = _settings.language;
    final l10n = lookupAppLocalizations(
      basicLocaleListResolution(
        language == null
            ? WidgetsBinding.instance.platformDispatcher.locales
            : [localeFromTag(language)],
        supportedLocales,
      ),
    );
    final loaded = _player.song != null;
    final items = [
      if (_settings.trayIcon) ...[
        (command: TrayCommand.show, label: l10n.showWindow, enabled: true),
        (
          command: TrayCommand.toggle,
          label: _player.playing ? l10n.pause : l10n.play,
          enabled: loaded || _library.songs.isNotEmpty,
        ),
        (command: TrayCommand.previous, label: l10n.previous, enabled: loaded),
        (
          command: TrayCommand.next,
          label: l10n.next,
          enabled: _player.queue.following != null,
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
    TrayCommand.toggle => _player.toggle(),
    TrayCommand.previous => _player.previous(),
    TrayCommand.next => _player.next(),
    TrayCommand.quit => _platform.quit(),
  });
}
