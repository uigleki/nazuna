import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/collections.dart';
import '../data/store.dart';
import 'scanner.dart';
import 'search.dart';
import 'song.dart';
import 'sort.dart';

/// A named set of songs: an artist, an album, or a folder.
class SongGroup {
  SongGroup(this.name, this.songs, {String? sortName})
    : sortKey = sortKeyOf(sortName ?? name);

  final String name;
  final List<Song> songs;
  final String sortKey;

  /// The song whose cover stands for the group.
  Song get face =>
      songs.firstWhere((s) => s.hasCover, orElse: () => songs.first);
}

/// Where the files to scan come from on this platform.
abstract interface class MusicSource {
  Future<ScanRequest> request(Map<String, Song> known);

  /// Changes not covered by watching the scanned directories.
  Stream<void> get changes;
}

class Library extends ChangeNotifier {
  Library(this._cache, this._addedFile, this._source);

  final JsonFile _cache;

  /// Outlives the cache, and keeps songs that are gone for now.
  final JsonFile _addedFile;
  final MusicSource _source;

  /// Everything scanned, including songs too short to show.
  Map<String, Song> _scanned = const {};
  Duration _shortest = Duration.zero;
  List<Song> _songs = const [];
  Map<String, Song> _byPath = const {};
  Map<String, Song> _byId = const {};
  Map<String, int> _added = {};
  bool _ready = false;
  bool _scanning = false;
  bool _again = false;
  Object? _error;
  List<SongGroup>? _artists;
  List<SongGroup>? _albums;
  List<SongGroup>? _folders;
  final _watches = <String, StreamSubscription<void>>{};
  StreamSubscription<void>? _changes;
  late final _rescan = Debouncer(const Duration(milliseconds: 700), scanNow);

  /// Sorted by title.
  List<Song> get songs => _songs;

  /// False until the first scan or a cached library is available.
  bool get ready => _ready;
  bool get scanning => _scanning;
  Object? get error => _error;

  Song? byPath(String path) => _byPath[path];

  /// Songs shorter than this are left out.
  /// Those of unknown length stay.
  set shortest(Duration value) {
    if (value == _shortest) return;
    _shortest = value;
    _set(_scanned.values.toList());
    notifyListeners();
  }

  /// Finds hidden songs as well, which a queue or a playlist keeps.
  Song? resolve(SongRef ref) {
    final there = _scanned[ref.path];
    return there != null && there.id == ref.id ? there : _byId[ref.id] ?? there;
  }

  Future<void> start() async {
    if (await _addedFile.read() case final Map<String, Object?> json) {
      _added = json.cast<String, int>();
    }
    final json = await _cache.read();
    if (json is List && json.isNotEmpty) {
      try {
        _set([for (final j in json) Song.fromJson(j as Map<String, Object?>)]);
        _ready = true;
        notifyListeners();
      } on TypeError {
        // Written by another version; the scan rebuilds it
      }
    }
    _changes = _source.changes.listen((_) => _rescan());
    await scanNow();
  }

  void rescanSoon() => _rescan();

  Future<void> scanNow() async {
    if (_scanning) {
      _again = true;
      return;
    }
    _scanning = true;
    final known = _scanned.isNotEmpty;
    var unsaved = false;
    notifyListeners();
    try {
      final request = await _source.request(_scanned);
      if (_error != null) {
        _error = null;
        _ready = known;
        notifyListeners();
      }
      await for (final result in scan(request, _added)) {
        // A partial rescan would make known songs vanish for a moment.
        if (!result.done && known) continue;
        final changed = !_same(result.songs);
        if (changed) _set(result.songs);
        unsaved |= changed;
        if (result.done) {
          _ready = true;
          _watch(result.directories);
          _remember();
          if (unsaved) {
            unawaited(
              _cache.write([for (final s in _scanned.values) s.toJson()]),
            );
          }
        }
        if (changed || result.done) notifyListeners();
      }
    } on Exception catch (e) {
      _error = e;
      _ready = true;
    } on StateError catch (e) {
      _error = e;
      _ready = true;
    } finally {
      _scanning = false;
      notifyListeners();
    }
    if (_again) {
      _again = false;
      _rescan();
    }
  }

  void _remember() {
    final fresh = {
      for (final s in _scanned.values)
        if (!_added.containsKey(s.id)) s.id: s.added,
    };
    if (fresh.isEmpty) return;
    _added = {..._added, ...fresh};
    unawaited(_addedFile.write(_added));
  }

  bool _same(List<Song> songs) =>
      songs.length == _scanned.length &&
      songs.every((s) => _scanned[s.path]?.signature == s.signature);

  void _set(List<Song> songs) {
    final all = List.of(songs)..sort(_byTitle);
    _scanned = {for (final s in all) s.path: s};
    _byId = {for (final s in all.reversed) s.id: s};
    _songs = [
      for (final s in all)
        if (s.duration == Duration.zero || s.duration >= _shortest) s,
    ];
    _byPath = {for (final s in _songs) s.path: s};
    _artists = _albums = _folders = null;
  }

  static int _byTitle(Song a, Song b) {
    final order = a.sortKey.compareTo(b.sortKey);
    return order != 0 ? order : a.path.compareTo(b.path);
  }

  /// Oldest album first, then each album in its own order.
  /// Songs without a date or an album come last.
  static int _byRelease(Song a, Song b) {
    final years = (yearOf(a.date) ?? 9999).compareTo(yearOf(b.date) ?? 9999);
    if (years != 0) return years;
    if (a.album.isEmpty != b.album.isEmpty) return a.album.isEmpty ? 1 : -1;
    final albums = a.album.compareTo(b.album);
    return albums != 0 ? albums : _byTrack(a, b);
  }

  static int _byTrack(Song a, Song b) {
    if (a.disc != b.disc) return a.disc - b.disc;
    if (a.track != b.track) return a.track - b.track;
    return _byTitle(a, b);
  }

  void _watch(List<String> directories) {
    final wanted = directories.toSet();
    // Files may have arrived between the scan and the watch
    if (!_watches.keys.toSet().containsAll(wanted)) _rescan();
    _watches.removeWhere((path, subscription) {
      if (wanted.contains(path)) return false;
      subscription.cancel();
      return true;
    });
    for (final path in wanted) {
      // Renewed each time, because a replaced symlink keeps its path but leaves the old watch on the directory it used to name.
      _watches[path]?.cancel();
      var heard = false;
      _watches[path] = Directory(path)
          .watch(recursive: Platform.isWindows)
          .where((e) => e is! FileSystemModifyEvent || e.contentChanged)
          .listen(
            (_) {
              heard = true;
              _rescan();
            },
            onError: (Object _) {
              // Windows ends a watch that more changes reach than it can hold.
              // One that never worked, as on some network shares, would fail again after every scan.
              if (!Platform.isWindows || !heard) return;
              _watches.remove(path);
              _rescan();
            },
            cancelOnError: true,
          );
    }
  }

  List<SongGroup> get artists => _artists ??= _group(
    (s) => [for (final a in s.artists) (a, a)],
    order: _byRelease,
    // The tag covers everyone on the song at once
    sortName: (s) => s.artists.length == 1 ? s.artistSort : null,
  );

  List<SongGroup> get albums => _albums ??= _group(
    (s) => s.album.isEmpty ? const [] : [(s.albumKey, s.album)],
    order: _byTrack,
    sortName: (s) => s.albumSort,
  );

  List<SongGroup> get folders =>
      _folders ??= _group((s) => [(s.folder, p.basename(s.folder))]);

  SongGroup? artist(String name) =>
      artists.where((g) => g.name == name).firstOrNull;
  SongGroup? album((String, String) key) =>
      albums.where((g) => g.songs.first.albumKey == key).firstOrNull;
  SongGroup? folder(String path) =>
      folders.where((g) => g.songs.first.folder == path).firstOrNull;
  List<Song> genre(String name) =>
      _songs.where((s) => s.genres.contains(name)).toList();

  List<SongGroup> _group<K>(
    Iterable<(K, String)> Function(Song) keys, {
    int Function(Song, Song)? order,
    String? Function(Song)? sortName,
  }) {
    final names = <K, String>{};
    final groups = <K, List<Song>>{};
    for (final song in _songs) {
      for (final (key, name) in keys(song)) {
        names[key] = name;
        (groups[key] ??= []).add(song);
      }
    }
    return [
      for (final MapEntry(:key, value: songs) in groups.entries)
        SongGroup(
          names[key]!,
          order == null ? songs : (songs..sort(order)),
          sortName: sortName == null
              ? null
              : songs.map(sortName).nonNulls.firstOrNull,
        ),
    ]..sort((a, b) => a.sortKey.compareTo(b.sortKey));
  }

  @override
  void dispose() {
    _changes?.cancel();
    _rescan.cancel();
    for (final watch in _watches.values) {
      watch.cancel();
    }
    super.dispose();
  }
}

/// Songs matching every term of [query], best matches first.
List<Song> searchSongs(List<Song> songs, String query) =>
    search(songs, query, (s) => s.search);

/// Groups whose name, or [also], matches every term of [query], best matches first.
List<SongGroup> searchGroups(
  List<SongGroup> groups,
  String query, {
  String Function(SongGroup)? also,
}) => search(
  groups,
  query,
  (g) => _groupKeys[g] ??= searchKey([g.name, ?also?.call(g)]),
);

final _groupKeys = Expando<String>();

/// Items whose key, made by [searchKey], matches every term of [query].
/// Those with a line starting with the query come first, above all the first line, and those with a term only matched loosely come last.
List<T> search<T>(List<T> items, String query, String Function(T) keyOf) {
  final terms = searchTerms(query);
  if (terms.isEmpty) return items;
  final whole = terms.join(' ');
  final ranked = <(int, int, int, T)>[];
  for (final (i, item) in items.indexed) {
    final key = keyOf(item);
    final loose = _looseness(key, terms);
    if (loose == null) continue;
    final lines = key.split('\n');
    final rank = loose > 0
        ? 3
        : lines.first.startsWith(whole)
        ? 0
        : lines.any((line) => line.startsWith(whole))
        ? 1
        : 2;
    ranked.add((rank, loose, i, item));
  }
  ranked.sort(
    (a, b) => a.$1 != b.$1
        ? a.$1 - b.$1
        : a.$2 != b.$2
        ? a.$2 - b.$2
        : a.$3 - b.$3,
  );
  return [for (final (_, _, _, item) in ranked) item];
}

/// The places in [items] of those matching every term of [query], in order.
List<int> filter<T>(List<T> items, String query, String Function(T) keyOf) {
  final terms = searchTerms(query);
  return [
    for (final (i, item) in items.indexed)
      if (_looseness(keyOf(item), terms) != null) i,
  ];
}

/// How loosely [key] holds every term: null if one is missing, 0 if each is there as typed, and more the further apart the letters of the others lie.
int? _looseness(String key, List<String> terms) {
  var total = 0;
  for (final term in terms) {
    if (key.contains(term)) continue;
    int? best;
    for (final line in key.split('\n')) {
      final spread = _spread(line, term);
      if (spread != null && (best == null || spread < best)) best = spread;
    }
    if (best == null) return null;
    total += 1 + best;
  }
  return total;
}

/// How far apart the letters of [term] lie in [line], in order, as fzf matches them: the gaps between them, less a little for each letter that starts a word.
/// Null where they aren't all there, or so far apart that they would match nearly anything.
int? _spread(String line, String term) {
  if (term.length < 2) return null;
  var t = 0;
  var end = -1;
  for (var i = 0; i < line.length; i++) {
    if (line.codeUnitAt(i) == term.codeUnitAt(t) && ++t == term.length) {
      end = i;
      break;
    }
  }
  if (end < 0) return null;
  // Back from the end for the tightest start
  var start = end;
  t = term.length - 1;
  for (var i = end; i >= 0; i--) {
    if (line.codeUnitAt(i) == term.codeUnitAt(t) && --t < 0) {
      start = i;
      break;
    }
  }
  var starts = 0;
  t = 0;
  for (var i = start; i <= end && t < term.length; i++) {
    if (line.codeUnitAt(i) != term.codeUnitAt(t)) continue;
    t++;
    if (i == 0 || line.codeUnitAt(i - 1) == 0x20) starts++;
  }
  // Letters that start words may be far apart, as in an abbreviation.
  final gaps = end - start + 1 - term.length;
  if (gaps > term.length - 2 + starts * 2) return null;
  return math.max(0, gaps * 2 - starts);
}
