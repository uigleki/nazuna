import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:xdg_directories/xdg_directories.dart';

import '../data/settings.dart';
import '../library/library.dart';
import '../library/lyrics.dart';
import '../library/m3u.dart';
import '../library/scanner.dart';
import '../model/song.dart';
import '../playback/lyrics_controller.dart';
import 'floating_lyrics.dart';
import 'home_widget.dart';
import 'tray_icon.dart';

const _channel = MethodChannel('nazuna/platform');

/// What differs between the systems outside the interface.
abstract class AppPlatform implements MusicSource, LyricsSource {
  AppPlatform(this._settings) {
    _channel.setMethodCallHandler(_onCall);
    _chosen = (_settings.folders, _settings.folderRules);
    _settings.addListener(_onSettings);
  }

  final Settings _settings;
  late (List<String>?, Map<String, bool>) _chosen;

  void _onSettings() {
    final chosen = (_settings.folders, _settings.folderRules);
    if (chosen == _chosen) return;
    _chosen = chosen;
    _changes.add(null);
  }

  static Future<AppPlatform> current(Settings settings) async =>
      Platform.isAndroid
      ? AndroidPlatform(settings)
      : DesktopPlatform(settings, await _musicFolder());

  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  final _opened = StreamController<List<OpenedFile>>();

  /// The files other apps open with this one, kept until something listens.
  Stream<List<OpenedFile>> get opened => _opened.stream;

  Future<Object?> _onCall(MethodCall call);

  /// Asks for a playlist file.
  /// Its folder is known where relative paths in it can be followed.
  Future<PlaylistFile?> openPlaylist(String title) async {
    // Android has no type for every playlist, and would gray the others out.
    final file = await _pick(
      title,
      Platform.isAndroid ? null : _playlistExtensions,
    );
    if (file == null) return null;
    return (
      name: p.basenameWithoutExtension(file.name),
      text: decodeM3u(await file.readAsBytes()),
      folder: Platform.isAndroid ? null : p.dirname(file.path!),
    );
  }

  /// Asks where to save a playlist file, and returns whether it was saved.
  Future<bool> savePlaylist(String title, String name, String text) => _save(
    title,
    '${name.replaceAll(_notInNames, '_')}.m3u8',
    text,
    mimeType: 'audio/x-mpegurl',
    extensions: _saveExtensions,
  );

  /// Asks for a backup file, and returns its text.
  Future<String?> openBackup(String title) async {
    final file = await _pick(title, _backupExtensions);
    return file == null ? null : utf8.decode(await file.readAsBytes());
  }

  /// Asks where to save a backup file, and returns whether it was saved.
  Future<bool> saveBackup(String title, String text) => _save(
    title,
    'nazuna-${DateTime.now().toIso8601String().substring(0, 10)}.json',
    text,
    mimeType: 'application/json',
    extensions: _backupExtensions,
  );

  /// Asks for a file, of any type without [extensions].
  Future<PlatformFile?> _pick(String title, List<String>? extensions) =>
      FilePicker.pickFile(
        dialogTitle: title,
        type: extensions == null ? FileType.any : FileType.custom,
        allowedExtensions: extensions,
        windowsOptions: const WindowsOptions(lockParentWindow: true),
      );

  Future<bool> _save(
    String title,
    String fileName,
    String text, {
    required String mimeType,
    required List<String> extensions,
  }) async {
    final saved = await FilePicker.saveFile(
      dialogTitle: title,
      fileName: fileName,
      bytes: utf8.encode(text),
      mimeType: mimeType,
      windowsOptions: WindowsOptions(
        saveExtensions: extensions,
        lockParentWindow: true,
      ),
      linuxOptions: LinuxOptions(saveExtensions: extensions),
    );
    return saved != null;
  }

  static const _backupExtensions = ['json'];

  /// Linux tells upper case from lower.
  static const _playlistExtensions = ['m3u', 'm3u8', 'M3U', 'M3U8'];
  static const _saveExtensions = ['m3u8', 'm3u'];

  /// What a file name may not hold.
  static final _notInNames = RegExp(
    Platform.isWindows ? r'[<>:"/\\|?*\x00-\x1F]' : '/',
  );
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
class DesktopPlatform extends AppPlatform {
  DesktopPlatform(super._settings, this.defaultFolder);

  final String defaultFolder;

  /// Runs before the program exits.
  Future<void> Function() beforeQuit = () async {};

  /// Runs a command from the tray icon.
  void Function(TrayCommand command) onTray = (_) {};

  AppTrayIcon? _tray;

  /// Puts the icon in the tray, with [items] as its menu.
  /// No items take it away.
  void showTray(List<TrayItem> items) {
    if (items.isEmpty) {
      _tray?.dispose();
      _tray = null;
    } else if (_tray case final tray?) {
      tray.update(items);
    } else {
      _tray = AppTrayIcon(items, (command) => onTray(command));
    }
  }

  @override
  Future<Object?> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'closing':
        if (_settings.closeToTray) {
          await _channel.invokeMethod('hide');
        } else {
          await quit();
        }
      case 'shown':
        _changes.add(null);
      case 'open':
        open((call.arguments as List).cast());
    }
    return null;
  }

  void open(List<String> paths) => _opened.add([
    for (final path in paths)
      (
        name: p.basename(path),
        path: p.absolute(path),
        matches: _sameFile(p.absolute(path)),
      ),
  ]);

  /// The library may reach the file at [path] through a link.
  static bool Function(Song) _sameFile(String path) {
    final size = File(path).statSync().size;
    final real = _resolve(path);
    return (song) =>
        p.equals(song.path, path) ||
        song.size == size && p.equals(_resolve(song.path), real);
  }

  static String _resolve(String path) {
    try {
      return File(path).resolveSymbolicLinksSync();
    } on FileSystemException {
      return path;
    }
  }

  Future<void> raise() => _channel.invokeMethod('raise');

  /// Lets the input method take keys, or keeps it off them.
  /// Flutter leaves it on at all times on Windows, where one for Chinese takes the keys of shortcuts as well.
  Future<void> setInputMethod({required bool on}) async {
    if (Platform.isWindows) await _channel.invokeMethod('inputMethod', on);
  }

  Future<void> quit() async {
    try {
      await beforeQuit();
    } finally {
      showTray(const []);
      await _channel.invokeMethod('quit');
    }
  }

  /// Asks for a folder to take music from.
  Future<void> addFolder(String title) async {
    final folder = await FilePicker.pickDirectory(
      dialogTitle: title,
      windowsOptions: const WindowsOptions(lockParentWindow: true),
    );
    // A directory URI ends with a slash, unlike the folders in the settings.
    final path = folder == null ? null : p.normalize(folder.toFilePath());
    if (path == null || folders.contains(path)) return;
    _settings.setFolders([...folders, path]);
  }

  /// Takes no more music from [folder], and returns a function that undoes it.
  /// Without any folder, the default one is used again.
  void Function() removeFolder(String folder) {
    final before = _settings.folders;
    final rest = [
      for (final f in folders)
        if (f != folder) f,
    ];
    _settings.setFolders(rest.isEmpty ? null : rest);
    return () => _settings.setFolders(before);
  }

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

Future<String> _musicFolder() async {
  final home =
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME']!;
  // Windows has no path for a folder that is missing.
  final path = Platform.isWindows
      ? await PathProviderWindows().getPath(_musicFolderId)
      : getUserDirectory('MUSIC')?.path;
  // Without a music folder, xdg-user-dir gives the home folder.
  return path == null || path.isEmpty || p.equals(path, home)
      ? p.join(home, 'Music')
      : path;
}

/// FOLDERID_Music, whose name in path_provider_windows the analyzer can't see.
const _musicFolderId = '{4BD8D571-6D19-48D3-BE97-422220080E43}';

class AndroidPlatform extends AppPlatform {
  AndroidPlatform(super._settings);

  /// How many songs the last query found in each folder, including excluded ones.
  Map<String, int> foundFolders = const {};

  late final FloatingLyrics floatingLyrics;
  late final HomeWidget homeWidget;

  /// The per-app language Android last had, on Android 13 and later.
  String? _appLanguage;
  bool _hasAppLanguage = false;

  @override
  Future<Object?> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'musicChanged':
        _changes.add(null);
      case 'opened':
        await takeOpened();
      case 'languageChanged' when _hasAppLanguage:
        await _readAppLanguage();
    }
    return null;
  }

  /// Takes the file this app was last asked to open.
  /// The apps that share one give its name and size, but rarely its path.
  Future<void> takeOpened() async {
    final file = await _channel.invokeMapMethod<String, Object?>('takeOpened');
    if (file == null) return;
    final name = file['name']! as String;
    final size = file['size'] as int?;
    _opened.add([
      (
        name: name,
        path: null,
        matches: (song) =>
            p.basename(song.path) == name &&
            (size == null || song.size == size),
      ),
    ]);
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

  /// Lets the user send [song] to another app, and returns whether its file is still there.
  Future<bool> share(Song song) async =>
      (await _channel.invokeMethod<bool>('share', {'path': song.path}))!;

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
