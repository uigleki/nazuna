import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Colors;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../library/loudness.dart';
import '../playback/equalizer.dart';

enum Section { songs, artists, albums, genres, playlists, folders }

enum SongSort { title, artist, added }

enum AlbumSort { title, artist, year, added }

enum ThemeChoice { system, light, dark }

enum SeekBarStyle { plain, moodbar, waveform, coloredWaveform }

/// The player's pages, from left to right.
enum PlayerPage { queue, cover, lyrics }

/// The colors the floating lyrics offer for what is being sung.
final floatingLyricsColors = [
  for (final color in [
    Colors.lightBlue.shade200,
    Colors.white,
    Colors.amber.shade200,
    Colors.green.shade200,
    Colors.pink.shade200,
    Colors.deepOrange.shade200,
  ])
    color.toARGB32(),
];

/// The highest length below which songs can be hidden, in seconds.
const longestShortest = 60;

/// Android's library takes in every folder, with the voice messages and sound clips of other apps, while the desktop's are picked.
final _defaultShortest = Platform.isAndroid ? 30 : 0;

/// The range of the player's lyrics size, relative to the size the layout picks.
const lyricsScales = (min: 0.8, max: 1.5);

/// The text sizes the floating lyrics offer, in sp.
const floatingLyricsSizes = (min: 12.0, max: 32.0);

class Settings extends ChangeNotifier {
  final _preferences = SharedPreferencesAsync();

  /// What was last saved.
  Map<String, Object?> _saved = const {};
  Future<void> _last = Future.value();

  /// Completes once every change so far is saved.
  Future<void> get settled => _last;

  List<Section> _order = List.of(Section.values);
  Set<Section> _hidden = {};
  List<String>? _folders;
  Map<String, bool> _folderRules = {};
  bool _trayIcon = true;
  bool _closeToTray = false;
  SongSort _sort = SongSort.title;
  AlbumSort _albumSort = AlbumSort.title;
  Set<Section> _grids = {};
  double _volume = 1;
  String? _lyricsTree;
  String? _language;
  ThemeChoice _theme = ThemeChoice.system;
  bool _floatingLyrics = false;
  bool _floatingLocked = false;
  (double, double) _floatingPosition = (0.5, 0.2);
  double _floatingSize = 20;
  int _floatingColor = floatingLyricsColors.first;
  ReplayGain _replayGain = const ReplayGain();
  Equalizer _equalizer = const Equalizer();
  String? _output;
  int _shortest = _defaultShortest;
  bool _coverColors = true;
  int? _coverSeed;
  bool _pureBlack = false;
  double _lyricsScale = 1;
  bool _keepScreenOn = false;
  bool _fades = false;
  bool _skipSilence = false;
  SeekBarStyle _seekBarStyle = SeekBarStyle.plain;
  PlayerPage _playerPage = PlayerPage.cover;
  bool _checkForUpdates = true;
  String? _announcedUpdate;

  List<Section> get order => _order;
  Set<Section> get hidden => _hidden;
  List<Section> get visibleSections => [
    for (final s in _order)
      if (!_hidden.contains(s)) s,
  ];

  /// Null until the user picks folders.
  List<String>? get folders => _folders;
  bool get trayIcon => _trayIcon;

  /// Without the icon, nothing would bring the window back.
  bool get closeToTray => _trayIcon && _closeToTray;
  SongSort get sort => _sort;
  AlbumSort get albumSort => _albumSort;

  /// Whether [section] shows large covers instead of a list.
  bool isGrid(Section section) => _grids.contains(section);
  double get volume => _volume;

  /// The folder Android lets the app read `.lrc` files from.
  String? get lyricsTree => _lyricsTree;

  /// A language tag, or null to follow the system.
  String? get language => _language;
  ThemeChoice get theme => _theme;

  /// Whether the playing song's cover colors the app.
  bool get coverColors => _coverColors;

  /// The color the last playing song's cover gave, as ARGB, for the app to open in.
  int? get coverSeed => _coverSeed;

  /// Whether the dark theme uses black instead of dark gray.
  bool get pureBlack => _pureBlack;

  /// Within [lyricsScales].
  double get lyricsScale => _lyricsScale;

  /// Whether Android's screen stays on while lyrics show and music plays.
  bool get keepScreenOn => _keepScreenOn;

  /// Whether pausing and playing fade the sound out and in.
  bool get fades => _fades;
  bool get skipSilence => _skipSilence;
  SeekBarStyle get seekBarStyle => _seekBarStyle;

  /// The page the player was left on.
  PlayerPage get playerPage => _playerPage;

  /// Whether starting the app looks for a newer version.
  bool get checkForUpdates => _checkForUpdates;

  /// The last newer version the user was told of.
  String? get announcedUpdate => _announcedUpdate;

  bool get floatingLyrics => _floatingLyrics;
  bool get floatingLocked => _floatingLocked;

  /// Where the floating lyrics are, as a fraction of the room they can move in on each axis.
  (double, double) get floatingPosition => _floatingPosition;

  /// In sp.
  double get floatingSize => _floatingSize;

  /// The current line's color, as ARGB.
  int get floatingColor => _floatingColor;

  ReplayGain get replayGain => _replayGain;
  Equalizer get equalizer => _equalizer;

  /// Files shorter than this many seconds are left out of the library.
  int get shortest => _shortest;

  /// The audio output's mpv name, or null for the system's default.
  String? get output => _output;

  /// On Linux and Windows the preferences are one file, not replaced whole, so a crash may damage it.
  Future<Map<String, Object?>> _read() async {
    try {
      return await _preferences.getAll();
    } on FormatException catch (e) {
      debugPrint('Could not read the settings: $e');
      final directory = await getApplicationSupportDirectory();
      final file = p.join(directory.path, 'shared_preferences.json');
      await File(file).rename('$file.damaged');
      return _preferences.getAll();
    }
  }

  Future<void> load() async {
    _apply(await _read());
    _saved = _values;
    notifyListeners();
  }

  /// What only makes sense on this device.
  static const _local = {
    'folders',
    'excluded',
    'included',
    'shortest',
    'volume',
    'lyricsTree',
    'floatingLyrics.on',
    'floatingLyrics.x',
    'floatingLyrics.y',
    'output',
    'coverSeed',
    'playerPage',
    'announcedUpdate',
  };

  /// The settings to take to another device.
  Map<String, Object?> get portable => {
    for (final MapEntry(:key, :value) in _values.entries)
      if (!_local.contains(key)) key: value,
  };

  /// Takes the settings [portable] gave.
  /// Throws a [TypeError] and changes nothing if one has the wrong type.
  void restore(Map<String, Object?> settings) {
    final before = _values;
    try {
      _apply({
        ...before,
        for (final key in portable.keys)
          if (settings.containsKey(key)) key: settings[key],
      });
    } on TypeError {
      _apply(before);
      rethrow;
    }
    _changed();
  }

  void _apply(Map<String, Object?> json) {
    Map<String, Object?> group(String name) => {
      for (final MapEntry(:key, :value) in json.entries)
        if (key.startsWith('$name.')) key.substring(name.length + 1): value,
    };
    List<String>? strings(String key) => (json[key] as List?)?.cast<String>();
    final byName = Section.values.asNameMap();
    final order = [
      for (final name in strings('order') ?? const <String>[]) ?byName[name],
    ];
    _order = [...order, ...Section.values.where((s) => !order.contains(s))];
    _hidden = {
      for (final name in strings('hidden') ?? const <String>[]) ?byName[name],
    };
    if (visibleSections.isEmpty) _hidden = {};
    _folders = strings('folders');
    _folderRules = {
      for (final f in strings('excluded') ?? const <String>[]) f: false,
      for (final f in strings('included') ?? const <String>[]) f: true,
    };
    _trayIcon = json['trayIcon'] != false;
    _closeToTray = json['closeToTray'] == true;
    _sort = SongSort.values.asNameMap()[json['sort']] ?? SongSort.title;
    _albumSort =
        AlbumSort.values.asNameMap()[json['albumSort']] ?? AlbumSort.title;
    _grids = {
      for (final name in strings('grids') ?? const <String>[]) ?byName[name],
    };
    _volume = ((json['volume'] as num?)?.toDouble() ?? 1).clamp(0, 1);
    _lyricsTree = json['lyricsTree'] as String?;
    _language = json['language'] as String?;
    _theme =
        ThemeChoice.values.asNameMap()[json['theme']] ?? ThemeChoice.system;
    final floating = group('floatingLyrics');
    double fraction(String key, double fallback) =>
        ((floating[key] as num?)?.toDouble() ?? fallback).clamp(0, 1);
    _floatingLyrics = floating['on'] == true;
    _floatingLocked = floating['locked'] == true;
    _floatingPosition = (fraction('x', 0.5), fraction('y', 0.2));
    _floatingSize = ((floating['size'] as num?)?.toDouble() ?? 20).clamp(
      floatingLyricsSizes.min,
      floatingLyricsSizes.max,
    );
    _floatingColor = floating['color'] as int? ?? _floatingColor;
    _output = json['output'] as String?;
    _coverColors = json['coverColors'] != false;
    _coverSeed = json['coverSeed'] as int?;
    _pureBlack = json['pureBlack'] == true;
    _keepScreenOn = json['keepScreenOn'] == true;
    _fades = json['fades'] == true;
    _skipSilence = json['skipSilence'] == true;
    _seekBarStyle =
        SeekBarStyle.values.asNameMap()[json['seekBarStyle']] ??
        SeekBarStyle.plain;
    _playerPage =
        PlayerPage.values.asNameMap()[json['playerPage']] ?? PlayerPage.cover;
    _checkForUpdates = json['checkForUpdates'] != false;
    _announcedUpdate = json['announcedUpdate'] as String?;
    _lyricsScale = ((json['lyricsScale'] as num?)?.toDouble() ?? 1).clamp(
      lyricsScales.min,
      lyricsScales.max,
    );
    _shortest = (json['shortest'] as int? ?? _defaultShortest).clamp(
      0,
      longestShortest,
    );
    _equalizer = Equalizer.fromJson(group('equalizer'));
    _replayGain = ReplayGain.fromJson(group('replayGain'));
  }

  void _changed() {
    notifyListeners();
    final before = _saved;
    _saved = _values;
    for (final MapEntry(:key, :value) in _saved.entries) {
      final old = before[key];
      if (value is List ? listEquals(value, old as List?) : value == old) {
        continue;
      }
      final saved = _last.then((_) => _save(key, value));
      _last = saved.catchError((_) {});
    }
  }

  Future<void> _save(String key, Object? value) => switch (value) {
    null => _preferences.remove(key),
    bool() => _preferences.setBool(key, value),
    int() => _preferences.setInt(key, value),
    double() => _preferences.setDouble(key, value),
    String() => _preferences.setString(key, value),
    List<String>() => _preferences.setStringList(key, value),
    _ => throw ArgumentError.value(value, key),
  };

  Map<String, Object?> get _values {
    Map<String, Object?> group(String name, Map<String, Object?> values) => {
      for (final MapEntry(:key, :value) in values.entries) '$name.$key': value,
    };
    return {
      'order': [for (final s in _order) s.name],
      'hidden': [for (final s in _hidden) s.name],
      'folders': _folders,
      for (final (key, value) in const [
        ('excluded', false),
        ('included', true),
      ])
        key: [
          for (final rule in _folderRules.entries)
            if (rule.value == value) rule.key,
        ],
      'trayIcon': _trayIcon,
      'closeToTray': _closeToTray,
      'sort': _sort.name,
      'albumSort': _albumSort.name,
      'grids': [for (final s in _grids) s.name],
      'volume': _volume,
      'lyricsTree': _lyricsTree,
      'language': _language,
      'theme': _theme.name,
      ...group('floatingLyrics', {
        'on': _floatingLyrics,
        'locked': _floatingLocked,
        'x': _floatingPosition.$1,
        'y': _floatingPosition.$2,
        'size': _floatingSize,
        'color': _floatingColor,
      }),
      ...group('replayGain', _replayGain.toJson()),
      ...group('equalizer', _equalizer.toJson()),
      'output': _output,
      'shortest': _shortest,
      'coverColors': _coverColors,
      'coverSeed': _coverSeed,
      'pureBlack': _pureBlack,
      'lyricsScale': _lyricsScale,
      'keepScreenOn': _keepScreenOn,
      'fades': _fades,
      'skipSilence': _skipSilence,
      'seekBarStyle': _seekBarStyle.name,
      'playerPage': _playerPage.name,
      'checkForUpdates': _checkForUpdates,
      'announcedUpdate': _announcedUpdate,
    };
  }

  void moveSection(int from, int to) {
    _order = List.of(_order);
    _order.insert(to, _order.removeAt(from));
    _changed();
  }

  /// Keeps at least one section visible.
  void setHidden(Section section, bool hidden) {
    if (hidden && visibleSections.length <= 1) return;
    _hidden = {..._hidden};
    hidden ? _hidden.add(section) : _hidden.remove(section);
    _changed();
  }

  void setFolders(List<String>? folders) {
    _folders = folders;
    _changed();
  }

  /// Whether Android's library takes in [folder].
  /// The nearest folder the user set decides, so new folders follow the one they appear in.
  bool includesFolder(String folder) {
    for (var at = folder; ; at = p.dirname(at)) {
      final rule = _folderRules[at];
      if (rule != null) return rule;
      if (at == p.dirname(at)) return true;
    }
  }

  /// Applies to everything inside [folder] as well.
  void setFolderIncluded(String folder, bool included) {
    _folderRules = {
      for (final MapEntry(:key, :value) in _folderRules.entries)
        if (key != folder && !p.isWithin(folder, key)) key: value,
    };
    if (includesFolder(folder) != included) _folderRules[folder] = included;
    _changed();
  }

  set trayIcon(bool value) {
    _trayIcon = value;
    _changed();
  }

  set closeToTray(bool value) {
    _closeToTray = value;
    _changed();
  }

  set sort(SongSort value) {
    _sort = value;
    _changed();
  }

  set albumSort(AlbumSort value) {
    _albumSort = value;
    _changed();
  }

  void setGrid(Section section, bool grid) {
    _grids = {
      for (final s in _grids)
        if (s != section) s,
      if (grid) section,
    };
    _changed();
  }

  set volume(double value) {
    _volume = value;
    _changed();
  }

  set lyricsTree(String? value) {
    _lyricsTree = value;
    _changed();
  }

  set language(String? value) {
    if (value == _language) return;
    _language = value;
    _changed();
  }

  set theme(ThemeChoice value) {
    _theme = value;
    _changed();
  }

  set playerPage(PlayerPage value) {
    if (value == _playerPage) return;
    _playerPage = value;
    _changed();
  }

  set checkForUpdates(bool value) {
    _checkForUpdates = value;
    _changed();
  }

  set announcedUpdate(String? value) {
    _announcedUpdate = value;
    _changed();
  }

  set floatingLyrics(bool value) {
    if (value == _floatingLyrics) return;
    _floatingLyrics = value;
    _changed();
  }

  set floatingLocked(bool value) {
    if (value == _floatingLocked) return;
    _floatingLocked = value;
    _changed();
  }

  set floatingPosition((double, double) value) {
    if (value == _floatingPosition) return;
    _floatingPosition = value;
    _changed();
  }

  set floatingSize(double value) {
    if (value == _floatingSize) return;
    _floatingSize = value;
    _changed();
  }

  set floatingColor(int value) {
    if (value == _floatingColor) return;
    _floatingColor = value;
    _changed();
  }

  set fades(bool value) {
    if (value == _fades) return;
    _fades = value;
    _changed();
  }

  set skipSilence(bool value) {
    if (value == _skipSilence) return;
    _skipSilence = value;
    _changed();
  }

  set seekBarStyle(SeekBarStyle value) {
    if (value == _seekBarStyle) return;
    _seekBarStyle = value;
    _changed();
  }

  set keepScreenOn(bool value) {
    if (value == _keepScreenOn) return;
    _keepScreenOn = value;
    _changed();
  }

  set lyricsScale(double value) {
    if (value == _lyricsScale) return;
    _lyricsScale = value;
    _changed();
  }

  set pureBlack(bool value) {
    if (value == _pureBlack) return;
    _pureBlack = value;
    _changed();
  }

  set coverColors(bool value) {
    if (value == _coverColors) return;
    _coverColors = value;
    _changed();
  }

  set coverSeed(int? value) {
    if (value == _coverSeed) return;
    _coverSeed = value;
    _changed();
  }

  set shortest(int value) {
    if (value == _shortest) return;
    _shortest = value;
    _changed();
  }

  set output(String? value) {
    if (value == _output) return;
    _output = value;
    _changed();
  }

  set equalizer(Equalizer value) {
    if (value == _equalizer) return;
    _equalizer = value;
    _changed();
  }

  set replayGain(ReplayGain value) {
    if (value == _replayGain) return;
    _replayGain = value;
    _changed();
  }
}
