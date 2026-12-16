import 'package:flutter/foundation.dart';

import 'store.dart';

enum Section {
  songs('Songs'),
  artists('Artists'),
  albums('Albums'),
  folders('Folders'),
  playlists('Playlists');

  const Section(this.label);
  final String label;
}

enum SongSort {
  title('Title'),
  artist('Artist'),
  added('Recently added');

  const SongSort(this.label);
  final String label;
}

class Settings extends ChangeNotifier {
  Settings(this._file);

  final JsonFile _file;

  List<Section> _order = List.of(Section.values);
  Set<Section> _hidden = {};
  List<String>? _folders;
  Set<String> _excluded = {};
  bool _quitOnClose = false;
  SongSort _sort = SongSort.title;
  double _volume = 1;
  String? _lyricsTree;

  List<Section> get order => _order;
  Set<Section> get hidden => _hidden;
  List<Section> get visibleSections => [
    for (final s in _order)
      if (!_hidden.contains(s)) s,
  ];

  /// Null until the user picks folders.
  List<String>? get folders => _folders;
  Set<String> get excluded => _excluded;
  bool get quitOnClose => _quitOnClose;
  SongSort get sort => _sort;
  double get volume => _volume;

  /// The folder Android lets the app read `.lrc` files from.
  String? get lyricsTree => _lyricsTree;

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
    _excluded = {...?strings('excluded')};
    _quitOnClose = json['quitOnClose'] == true;
    _sort = SongSort.values.asNameMap()[json['sort']] ?? SongSort.title;
    _volume = ((json['volume'] as num?)?.toDouble() ?? 1).clamp(0, 1);
    _lyricsTree = json['lyricsTree'] as String?;
    notifyListeners();
  }

  void _changed() {
    notifyListeners();
    _file.write({
      'order': [for (final s in _order) s.name],
      'hidden': [for (final s in _hidden) s.name],
      'folders': _folders,
      'excluded': _excluded.toList(),
      'quitOnClose': _quitOnClose,
      'sort': _sort.name,
      'volume': _volume,
      'lyricsTree': _lyricsTree,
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

  void setExcluded(String folder, bool excluded) {
    _excluded = {..._excluded};
    excluded ? _excluded.add(folder) : _excluded.remove(folder);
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
}
