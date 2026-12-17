import 'package:unorm_dart/unorm_dart.dart' as unorm;

import 'latin.dart';

final _accents = RegExp('[̀-ͯ]');

/// Folds case, width, and accents. Kana voicing marks are kept, because they
/// tell letters apart rather than accent them.
String fold(String text) =>
    unorm.nfkc(unorm.nfkd(text).replaceAll(_accents, '').toLowerCase());

/// The text a song is searched by: its folded fields, plus how a plain
/// keyboard spells them.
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
