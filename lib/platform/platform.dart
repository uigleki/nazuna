import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:xdg_directories/xdg_directories.dart';

import '../data/settings.dart';
import '../library/library.dart';
import '../library/m3u.dart';
import '../library/scanner.dart';
import '../library/song.dart';
import 'floating_lyrics.dart';
import 'status_notifier.dart';

const _channel = MethodChannel('nazuna/platform');

/// The music permission was refused.
class NoPermission implements Exception {
  const NoPermission();
}

/// What differs between the systems outside the interface.
abstract class AppPlatform implements MusicSource {
  AppPlatform() {
    _channel.setMethodCallHandler(_onCall);
  }

  static Future<AppPlatform> current(Settings settings) async =>
      Platform.isAndroid
      ? AndroidPlatform(settings)
      : Platform.isWindows
      ? WindowsPlatform(
          settings,
          await _windowsMusic() ??
              p.join(Platform.environment['USERPROFILE']!, 'Music'),
        )
      : LinuxPlatform(settings);

  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  Future<Object?> _onCall(MethodCall call);

  /// Reads the `.lrc` file beside [song].
  Future<String?> sidecarLyrics(Song song);

  /// Asks for a playlist file.
  /// Its folder is known where relative paths in it can be followed.
  Future<PlaylistFile?> openPlaylist(String title);

  /// Asks where to save a playlist file, and returns whether it was saved.
  Future<bool> savePlaylist(String title, String name, String text);
}

typedef PlaylistFile = ({String name, String text, String? folder});

/// Why a file could not be read or written, in the system's words.
String reasonOf(Exception error) => switch (error) {
  FileSystemException(:final osError?) => osError.message,
  FileSystemException(:final message) => message,
  PlatformException(:final message?) => message,
  PlatformException(:final code) => code,
  _ => '$error',
};

enum TrayCommand { show, toggle, previous, next, quit }

/// An entry in the menu of the tray icon.
typedef TrayItem = ({TrayCommand command, String label, bool enabled});

/// What the desktop systems share: a window, and folders the user picks.
abstract class DesktopPlatform extends AppPlatform {
  DesktopPlatform(this._settings);

  final Settings _settings;

  /// Decides what closing the window does.
  /// True hides it, false quits.
  bool Function() staysWhenClosed = () => false;

  /// Runs before the program exits.
  Future<void> Function() beforeQuit = () async {};

  /// Runs a command from the tray icon.
  void Function(TrayCommand command) onTray = (_) {};

  /// Puts the icon in the tray, if there is one, with [items] as its menu.
  /// No items take it away.
  Future<void> showTray(List<TrayItem> items);

  /// Whether the icon is in a tray, as a way back to a hidden window.
  bool get hasTray;

  /// Runs when the tray has been gone for longer than a panel takes to restart.
  void Function() onTrayLost = () {};

  bool _hidden = false;
  bool get hidden => _hidden;

  @override
  Future<Object?> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'closing':
        if (staysWhenClosed()) {
          _hidden = true;
          await _channel.invokeMethod('hide');
        } else {
          await quit();
        }
      case 'shown':
        _hidden = false;
        _changes.add(null);
      case 'tray':
        onTray(TrayCommand.values.byName(call.arguments as String));
    }
    return null;
  }

  Future<void> raise() => _channel.invokeMethod('raise');

  Future<void> quit() async {
    await beforeQuit();
    await _channel.invokeMethod('quit');
  }

  Future<String?> pickFolder(String title) =>
      _channel.invokeMethod<String>('pickFolder', {'title': title});

  @override
  Future<PlaylistFile?> openPlaylist(String title) async {
    final path = await _channel.invokeMethod<String>('openPlaylist', {
      'title': title,
    });
    if (path == null) return null;
    final bytes = await File(path).readAsBytes();
    return (
      name: p.basenameWithoutExtension(path),
      text: decodeM3u(bytes),
      folder: p.dirname(path),
    );
  }

  @override
  Future<bool> savePlaylist(String title, String name, String text) async {
    final path = await _channel.invokeMethod<String>('savePlaylist', {
      'title': title,
      'name': '${name.replaceAll(_notInNames, '_')}.m3u8',
    });
    if (path == null) return false;
    await File(path).writeAsString(text);
    return true;
  }

  /// What a file name may not hold.
  static final _notInNames = RegExp(
    Platform.isWindows ? r'[<>:"/\\|?*\x00-\x1F]' : '/',
  );

  String get defaultFolder;

  List<String> get folders => _settings.folders ?? [defaultFolder];

  @override
  Future<ScanRequest> request(Map<String, Song> known) async =>
      ScanRequest(roots: folders, known: known);

  @override
  Future<String?> sidecarLyrics(Song song) async {
    final base = p.withoutExtension(song.path);
    for (final extension in const ['.lrc', '.LRC']) {
      final file = File('$base$extension');
      if (file.existsSync()) return decodeLyrics(await file.readAsBytes());
    }
    return null;
  }
}

class LinuxPlatform extends DesktopPlatform {
  LinuxPlatform(super.settings);

  late final _tray = StatusNotifier(
    (command, {activationToken}) =>
        command == TrayCommand.show && activationToken != null
        ? _channel.invokeMethod('raise', {'activationToken': activationToken})
        : onTray(command),
    onLost: () => onTrayLost(),
  );

  @override
  Future<void> showTray(List<TrayItem> items) => _tray.show(items);

  @override
  bool get hasTray => _tray.taken;

  @override
  late final String defaultFolder = _linuxMusic();
}

class WindowsPlatform extends DesktopPlatform {
  WindowsPlatform(super.settings, this.defaultFolder);

  @override
  final String defaultFolder;

  @override
  bool get hasTray => _hasTray;
  bool _hasTray = false;

  @override
  Future<void> showTray(List<TrayItem> items) async {
    _hasTray = (await _channel.invokeMethod<bool>('showTray', [
      for (final item in items)
        {
          'command': item.command.name,
          'label': item.label,
          'enabled': item.enabled,
        },
    ]))!;
  }
}

String _linuxMusic() {
  final home = Platform.environment['HOME']!;
  final path = getUserDirectory('MUSIC')?.path;
  // Without a music folder, xdg-user-dir gives the home folder.
  return path == null || path.isEmpty || p.equals(path, home)
      ? p.join(home, 'Music')
      : path;
}

/// FOLDERID_Music, whose name in path_provider_windows the analyzer can't see.
const _musicFolder = '{4BD8D571-6D19-48D3-BE97-422220080E43}';

/// Null where the folder is missing.
Future<String?> _windowsMusic() => PathProviderWindows().getPath(_musicFolder);

class AndroidPlatform extends AppPlatform {
  AndroidPlatform(this._settings);

  final Settings _settings;

  /// How many songs the last query found in each folder, including excluded ones.
  Map<String, int> foundFolders = const {};

  late final FloatingLyrics floatingLyrics;

  /// The per-app language Android last had, on Android 13 and later.
  String? _appLanguage;
  bool _hasAppLanguage = false;

  @override
  Future<Object?> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'musicChanged':
        _changes.add(null);
      case 'languageChanged' when _hasAppLanguage:
        await _readAppLanguage();
    }
    return null;
  }

  /// From Android 13 on, the language setting is Android's per-app language, which its own settings change as well.
  Future<void> followAppLanguage() async {
    if (!await _readAppLanguage()) return;
    _hasAppLanguage = true;
    _settings.addListener(() {
      final tag = _settings.language;
      if (tag == _appLanguage) return;
      _appLanguage = tag;
      _channel.invokeMethod('setAppLanguage', {'tag': tag});
    });
  }

  Future<bool> _readAppLanguage() async {
    final tags = await _channel.invokeMethod<String>('appLanguage');
    if (tags == null) return false;
    _appLanguage = tags.isEmpty ? null : tags.split(',').first;
    _settings.language = _appLanguage;
    return true;
  }

  @override
  Future<ScanRequest> request(Map<String, Song> known) async {
    final found = await _channel.invokeListMethod<String>('music');
    if (found == null) throw const NoPermission();
    final files = [
      for (final f in found)
        if (audioExtensions.contains(p.extension(f).toLowerCase())) f,
    ];
    final folders = <String, int>{};
    for (final f in files) {
      folders.update(p.dirname(f), (n) => n + 1, ifAbsent: () => 1);
    }
    foundFolders = folders;
    return ScanRequest(
      files: [
        for (final f in files)
          if (_settings.includesFolder(p.dirname(f))) f,
      ]..sort(),
      known: known,
    );
  }

  /// Asks for the music permission, or opens the app's settings page once Android no longer shows the question.
  Future<void> askPermission() => _channel.invokeMethod('askPermission');

  Future<String?> pickLyricsFolder() =>
      _channel.invokeMethod<String>('pickLyricsFolder');

  @override
  Future<PlaylistFile?> openPlaylist(String title) async {
    final file = await _channel.invokeMapMethod<String, Object?>(
      'openPlaylist',
    );
    if (file == null) return null;
    return (
      name: p.basenameWithoutExtension(file['name'] as String? ?? ''),
      text: decodeM3u(file['bytes']! as Uint8List),
      folder: null,
    );
  }

  @override
  Future<bool> savePlaylist(String title, String name, String text) async =>
      await _channel.invokeMethod<bool>('savePlaylist', {
        'name': '$name.m3u8',
        'text': text,
      }) ??
      false;

  Future<void> keepScreenOn(bool on) =>
      _channel.invokeMethod('keepScreenOn', {'on': on});

  @override
  Future<String?> sidecarLyrics(Song song) async {
    final tree = _settings.lyricsTree;
    if (tree == null) return null;
    final bytes = await _channel.invokeMethod<Uint8List>('lyricsFile', {
      'tree': tree,
      'path': '${p.withoutExtension(song.path)}.lrc',
    });
    return bytes == null ? null : decodeLyrics(bytes);
  }
}

@visibleForTesting
String decodeLyrics(Uint8List bytes) {
  if (bytes.length >= 2) {
    final big = bytes[0] == 0xFE && bytes[1] == 0xFF;
    if (big || (bytes[0] == 0xFF && bytes[1] == 0xFE)) {
      final data = ByteData.sublistView(bytes);
      return String.fromCharCodes([
        for (var i = 2; i + 1 < bytes.length; i += 2)
          data.getUint16(i, big ? Endian.big : Endian.little),
      ]);
    }
  }
  return const Utf8Codec(allowMalformed: true).decode(bytes);
}
