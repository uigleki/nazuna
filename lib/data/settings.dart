import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../model/equalizer.dart';
import '../model/loudness.dart';
import 'settings_store.dart';

enum Section { songs, artists, albums, genres, playlists, folders }

enum SongSort { title, artist, added }

enum AlbumSort { title, artist, year, added }

/// How artists, genres, and folders are sorted, each on its own.
enum GroupSort { name, songs }

enum ThemeChoice { system, light, dark }

enum SeekBarStyle { plain, moodbar, waveform, coloredWaveform }

/// The player's pages, from left to right.
enum PlayerPage { queue, cover, lyrics }

/// The highest length below which songs can be hidden, in seconds.
const longestShortest = 60;

/// Android's library takes in every folder, with the voice messages and sound clips of other apps, while the desktop's are picked.
final _defaultShortest = Platform.isAndroid ? 30 : 0;

/// Where the volume goes when it was muted before the app knew what it had been, so that it is never suddenly loud.
const _defaultUnmuted = 0.5;

/// The range of the player's lyrics size, relative to the size the layout picks.
const lyricsScales = (min: 0.8, max: 1.5);

/// The text sizes the floating lyrics offer, in sp.
const floatingLyricsSizes = (min: 12.0, max: 32.0);

class Settings extends ChangeNotifier {
  Settings([SettingsStore? store]) : _store = store ?? SystemSettings() {
    _apply(const {});
    _saved = _values;
  }

  final SettingsStore _store;

  /// What was last saved.
  late Map<String, Object?> _saved;

  /// Completes once every change so far is saved.
  Future<void> get settled => _store.settled;

  late List<Section> _order;
  late Set<Section> _hidden;
  List<String>? _folders;
  late Map<String, bool> _folderRules;
  late bool _trayIcon;
  late bool _closeToTray;
  late SongSort _sort;
  late AlbumSort _albumSort;
  late Map<Section, GroupSort> _groupSorts;
  late Set<Section> _grids;
  late double _volume;
  late double _unmuted;
  late int _tagsRead;
  String? _lyricsTree;
  String? _language;
  late ThemeChoice _theme;
  late bool _floatingLyrics;
  late bool _floatingLocked;
  late (double, double) _floatingPosition;
  late double _floatingSize;
  int? _floatingColor;
  late ReplayGain _replayGain;
  late Equalizer _equalizer;
  String? _output;
  late int _shortest;
  int? _coverSeed;
  late bool _pureBlack;
  late double _lyricsScale;
  late bool _keepScreenOn;
  late bool _fades;
  late bool _skipSilence;
  late SeekBarStyle _seekBarStyle;
  late PlayerPage _playerPage;
  late bool _checkForUpdates;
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
  GroupSort groupSort(Section section) =>
      _groupSorts[section] ?? GroupSort.name;

  /// Whether [section] shows large covers instead of a list.
  bool isGrid(Section section) => _grids.contains(section);
  double get volume => _volume;

  /// The volume to come back to after a mute, never 0.
  double get unmuted => _unmuted;

  /// The [tagsVersion] that the library was last read with.
  int get tagsRead => _tagsRead;

  /// The folder Android lets the app read `.lrc` files from.
  String? get lyricsTree => _lyricsTree;

  /// A language tag, or null to follow the system.
  String? get language => _language;
  ThemeChoice get theme => _theme;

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

  /// The current line's color, as ARGB, or null to take the cover's.
  int? get floatingColor => _floatingColor;

  ReplayGain get replayGain => _replayGain;
  Equalizer get equalizer => _equalizer;

  /// Files shorter than this many seconds are left out of the library.
  int get shortest => _shortest;

  /// The audio output's mpv name, or null for the system's default.
  String? get output => _output;

  Future<void> load() async {
    _apply(await _store.read());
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
    'unmuted',
    'tagsRead',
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
    T choice<T extends Enum>(String key, List<T> values, T fallback) =>
        values.asNameMap()[json[key]] ?? fallback;
    double number(
      String key,
      double fallback, {
      double min = 0,
      double max = 1,
    }) => ((json[key] as num?)?.toDouble() ?? fallback).clamp(min, max);
    final byName = Section.values.asNameMap();
    List<Section> sections(String key) => [
      for (final name in strings(key) ?? const <String>[]) ?byName[name],
    ];
    final order = sections('order');
    _order = [...order, ...Section.values.where((s) => !order.contains(s))];
    _hidden = sections('hidden').toSet();
    if (visibleSections.isEmpty) _hidden = {};
    _folders = strings('folders');
    _folderRules = {
      for (final f in strings('excluded') ?? const <String>[]) f: false,
      for (final f in strings('included') ?? const <String>[]) f: true,
    };
    _trayIcon = json['trayIcon'] != false;
    _closeToTray = json['closeToTray'] == true;
    _sort = choice('sort', SongSort.values, SongSort.title);
    _albumSort = choice('albumSort', AlbumSort.values, AlbumSort.title);
    _groupSorts = {
      for (final section in Section.values)
        section: ?GroupSort.values.asNameMap()[json['${section.name}Sort']],
    };
    _grids = sections('grids').toSet();
    _volume = number('volume', 1);
    final unmuted = (json['unmuted'] as num?)?.toDouble() ?? 0;
    _unmuted = unmuted > 0 && unmuted <= 1 ? unmuted : _defaultUnmuted;
    _tagsRead = json['tagsRead'] as int? ?? 0;
    _lyricsTree = json['lyricsTree'] as String?;
    _language = json['language'] as String?;
    _theme = choice('theme', ThemeChoice.values, ThemeChoice.system);
    _floatingLyrics = json['floatingLyrics.on'] == true;
    _floatingLocked = json['floatingLyrics.locked'] == true;
    _floatingPosition = (
      number('floatingLyrics.x', 0.5),
      number('floatingLyrics.y', 0.2),
    );
    _floatingSize = number(
      'floatingLyrics.size',
      20,
      min: floatingLyricsSizes.min,
      max: floatingLyricsSizes.max,
    );
    _floatingColor = json['floatingLyrics.color'] as int?;
    _output = json['output'] as String?;
    _coverSeed = json['coverSeed'] as int?;
    _pureBlack = json['pureBlack'] == true;
    _keepScreenOn = json['keepScreenOn'] == true;
    _fades = json['fades'] == true;
    _skipSilence = json['skipSilence'] == true;
    _seekBarStyle = choice(
      'seekBarStyle',
      SeekBarStyle.values,
      SeekBarStyle.plain,
    );
    _playerPage = choice('playerPage', PlayerPage.values, PlayerPage.cover);
    _checkForUpdates = json['checkForUpdates'] != false;
    _announcedUpdate = json['announcedUpdate'] as String?;
    _lyricsScale = number(
      'lyricsScale',
      1,
      min: lyricsScales.min,
      max: lyricsScales.max,
    );
    _shortest = (json['shortest'] as int? ?? _defaultShortest).clamp(
      0,
      longestShortest,
    );
    _equalizer = Equalizer.fromJson(group('equalizer'));
    _replayGain = ReplayGain.fromJson(group('replayGain'));
  }

  void _changed() {
    if (_save()) notifyListeners();
  }

  /// Saves what differs, and returns whether anything did.
  /// Enough alone for what the player, its sheet, or the artwork tells its own listeners of, so that not the whole app follows a volume drag.
  bool _save() {
    final before = _saved;
    _saved = _values;
    var changed = false;
    for (final MapEntry(:key, :value) in _saved.entries) {
      final old = before[key];
      if (value is List ? listEquals(value, old as List?) : value == old) {
        continue;
      }
      changed = true;
      _store.set(key, value);
    }
    return changed;
  }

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
      for (final section in const [
        Section.artists,
        Section.genres,
        Section.folders,
      ])
        '${section.name}Sort': groupSort(section).name,
      'grids': [for (final s in _grids) s.name],
      'volume': _volume,
      'unmuted': _unmuted,
      'tagsRead': _tagsRead,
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

  /// The folders the user took in or left out by hand, which a change replaces whole.
  Map<String, bool> get folderRules => _folderRules;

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

  void setGroupSort(Section section, GroupSort value) {
    _groupSorts = {..._groupSorts, section: value};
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
    _save();
  }

  set unmuted(double value) {
    _unmuted = value;
    _save();
  }

  set tagsRead(int value) {
    _tagsRead = value;
    _save();
  }

  set lyricsTree(String? value) {
    _lyricsTree = value;
    _changed();
  }

  set language(String? value) {
    _language = value;
    _changed();
  }

  set theme(ThemeChoice value) {
    _theme = value;
    _changed();
  }

  set playerPage(PlayerPage value) {
    _playerPage = value;
    _save();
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
    _floatingLyrics = value;
    _changed();
  }

  set floatingLocked(bool value) {
    _floatingLocked = value;
    _changed();
  }

  set floatingPosition((double, double) value) {
    _floatingPosition = value;
    _changed();
  }

  set floatingSize(double value) {
    _floatingSize = value;
    _changed();
  }

  set floatingColor(int? value) {
    _floatingColor = value;
    _changed();
  }

  set fades(bool value) {
    _fades = value;
    _changed();
  }

  set skipSilence(bool value) {
    _skipSilence = value;
    _changed();
  }

  set seekBarStyle(SeekBarStyle value) {
    _seekBarStyle = value;
    _changed();
  }

  set keepScreenOn(bool value) {
    _keepScreenOn = value;
    _changed();
  }

  set lyricsScale(double value) {
    _lyricsScale = value;
    _changed();
  }

  set pureBlack(bool value) {
    _pureBlack = value;
    _changed();
  }

  set coverSeed(int? value) {
    _coverSeed = value;
    _save();
  }

  set shortest(int value) {
    _shortest = value;
    _changed();
  }

  set output(String? value) {
    _output = value;
    _changed();
  }

  set equalizer(Equalizer value) {
    _equalizer = value;
    _changed();
  }

  set replayGain(ReplayGain value) {
    _replayGain = value;
    _changed();
  }
}
