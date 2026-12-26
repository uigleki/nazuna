import 'dart:math' as math;

import 'package:unorm_dart/unorm_dart.dart' as unorm;

import '../model/song.dart';
import 'latin.dart';
import 'song_group.dart';

final _accents = RegExp('[̀-ͯ]');

/// Folds case, width, and accents.
/// Kana voicing marks are kept, because they tell letters apart rather than accent them.
String fold(String text) =>
    unorm.nfkc(unorm.nfkd(text).replaceAll(_accents, '').toLowerCase());

/// The text a song is searched by: its folded fields, plus how a plain keyboard spells them.
String searchKey(Iterable<String> fields) {
  final out = <String>{};
  for (final field in fields) {
    final folded = fold(field);
    out.add(folded);
    final latin = toLatin(folded);
    if (latin == folded) continue;
    out.add(latin.replaceAll(' ', ''));
    if (toInitials(folded) case final initials?) {
      out.add(initials.replaceAll(' ', ''));
    }
  }
  return out.join('\n');
}

/// Splits a query into the folded terms that must all match.
List<String> searchTerms(String query) =>
    fold(query).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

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
  final first = <T>[], line = <T>[], inside = <T>[];
  final loosely = <(int, int, T)>[];
  for (final (i, item) in items.indexed) {
    final key = keyOf(item);
    final loose = _looseness(key, terms);
    if (loose == null) continue;
    if (loose > 0) {
      loosely.add((loose, i, item));
    } else if (key.startsWith(whole)) {
      first.add(item);
    } else if (key.contains('\n$whole')) {
      line.add(item);
    } else {
      inside.add(item);
    }
  }
  loosely.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [
    ...first,
    ...line,
    ...inside,
    for (final (_, _, item) in loosely) item,
  ];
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
    for (var from = 0; from <= key.length;) {
      final next = key.indexOf('\n', from);
      final to = next < 0 ? key.length : next;
      final spread = _spread(key, from, to, term);
      if (spread != null && (best == null || spread < best)) best = spread;
      from = to + 1;
    }
    if (best == null) return null;
    total += 1 + best;
  }
  return total;
}

/// How far apart the letters of [term] lie in the line of [key] between [from] and [to], in order, as fzf matches them: the gaps between them, less a little for each letter that starts a word.
/// Null where they aren't all there, or so far apart that they would match nearly anything.
int? _spread(String key, int from, int to, String term) {
  if (term.length < 2) return null;
  var t = 0;
  var end = -1;
  for (var i = from; i < to; i++) {
    if (key.codeUnitAt(i) == term.codeUnitAt(t) && ++t == term.length) {
      end = i;
      break;
    }
  }
  if (end < 0) return null;
  // Back from the end for the tightest start
  var start = end;
  t = term.length - 1;
  for (var i = end; i >= from; i--) {
    if (key.codeUnitAt(i) == term.codeUnitAt(t) && --t < 0) {
      start = i;
      break;
    }
  }
  var starts = 0;
  t = 0;
  for (var i = start; i <= end && t < term.length; i++) {
    if (key.codeUnitAt(i) != term.codeUnitAt(t)) continue;
    t++;
    if (i == from || key.codeUnitAt(i - 1) == 0x20) starts++;
  }
  // Letters that start words may be far apart, as in an abbreviation.
  final gaps = end - start + 1 - term.length;
  if (gaps > term.length - 2 + starts * 2) return null;
  return math.max(0, gaps * 2 - starts);
}
