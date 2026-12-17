import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'store.dart';

enum Section { songs, artists, albums, folders, playlists }

enum SongSort { title, artist, added }

enum ThemeChoice { system, light, dark }

class Settings extends ChangeNotifier {
  Settings(this._file);

  final JsonFile _file;

  List<Section> _order = List.of(Section.values);
  Set<Section> _hidden = {};
  List<String>? _folders;
  Map<String, bool> _folderRules = {};
  bool _quitOnClose = false;
  SongSort _sort = SongSort.title;
  double _volume = 1;
  String? _lyricsTree;
  String? _language;
  ThemeChoice _theme = ThemeChoice.system;

  List<Section> get order => _order;
  Set<Section> get hidden => _hidden;
  List<Section> get visibleSections => [
    for (final s in _order)
      if (!_hidden.contains(s)) s,
  ];

  /// Null until the user picks folders.
  List<String>? get folders => _folders;
  bool get quitOnClose => _quitOnClose;
  SongSort get sort => _sort;
  double get volume => _volume;

  /// The folder Android lets the app read `.lrc` files from.
  String? get lyricsTree => _lyricsTree;

  /// A language tag, or null to follow the system.
  String? get language => _language;
  ThemeChoice get theme => _theme;

  Future<void> load() async {
    final json = await _file.read();
    if (json is! Map) return;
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
    _quitOnClose = json['quitOnClose'] == true;
    _sort = SongSort.values.asNameMap()[json['sort']] ?? SongSort.title;
    _volume = ((json['volume'] as num?)?.toDouble() ?? 1).clamp(0, 1);
    _lyricsTree = json['lyricsTree'] as String?;
    _language = json['language'] as String?;
    _theme =
        ThemeChoice.values.asNameMap()[json['theme']] ?? ThemeChoice.system;
    notifyListeners();
  }

  void _changed() {
    notifyListeners();
    _file.write({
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
      'quitOnClose': _quitOnClose,
      'sort': _sort.name,
      'volume': _volume,
      'lyricsTree': _lyricsTree,
      'language': _language,
      'theme': _theme.name,
    });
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

  /// Whether Android's library takes in [folder]. The nearest folder the user
  /// set decides, so new folders follow the one they appear in.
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

  set quitOnClose(bool value) {
    _quitOnClose = value;
    _changed();
  }

  set sort(SongSort value) {
    _sort = value;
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
}
