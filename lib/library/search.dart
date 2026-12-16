import 'package:lpinyin/lpinyin.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

final _accents = RegExp('[̀-ͯ]');
final _han = RegExp(r'[㐀-鿿豈-﫿]');
final _kana = RegExp(r'[぀-ヿ]');

/// Folds case, width, and accents. Kana voicing marks are kept, because they
/// tell letters apart rather than accent them.
String fold(String text) =>
    unorm.nfkc(unorm.nfkd(text).replaceAll(_accents, '').toLowerCase());

/// The text a song is searched by: its folded fields, plus the pinyin and
/// pinyin initials of fields that may be Chinese.
String searchKey(Iterable<String> fields, {required bool chinese}) {
  final out = <String>{};
  for (final field in fields) {
    final folded = fold(field);
    out.add(folded);
    if (chinese && _han.hasMatch(field) && !_kana.hasMatch(field)) {
      final pinyin = PinyinHelper.getPinyinE(
        folded,
        separator: ' ',
        defPinyin: ' ',
        format: PinyinFormat.WITHOUT_TONE,
      ).toLowerCase();
      out
        ..add(pinyin.replaceAll(' ', ''))
        ..add(
          PinyinHelper.getShortPinyin(folded).toLowerCase().replaceAll(' ', ''),
        );
    }
  }
  return out.join('\n');
}

/// Splits a query into the folded terms that must all match.
List<String> searchTerms(String query) =>
    fold(query).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
