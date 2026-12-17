import 'package:unorm_dart/unorm_dart.dart' as unorm;

import 'search.dart';

final _voicing = RegExp('[\u3099\u309A]');
final _katakana = RegExp('[\u30A1-\u30F6]');
final _digits = RegExp(r'\d+');
final _latin = RegExp('[a-z]');
final _kana = RegExp('[\u3041-\u3096]');
final _han = RegExp(r'\p{Script=Han}', unicode: true);
final _letter = RegExp(r'\p{L}', unicode: true);

const _small = {
  'ぁ': 'あ', 'ぃ': 'い', 'ぅ': 'う', 'ぇ': 'え', 'ぉ': 'お', //
  'っ': 'つ', 'ゃ': 'や', 'ゅ': 'ゆ', 'ょ': 'よ', 'ゎ': 'わ',
  'ゕ': 'か', 'ゖ': 'け',
};
const _rows = 'あかさたなはまやらわ';

/// A key that sorts names the way their language reads them: symbols and
/// digits, then Latin letters and pinyin together, then kana, then kanji whose
/// reading is unknown, then other scripts.
///
/// The first character is the group, so [letterOf] always agrees with the
/// order.
String sortKeyOf(String text, {bool chinese = true}) {
  final lines = searchKey([
    text.replaceAll('\n', ' '),
  ], chinese: chinese).split('\n');
  final reading = lines.length > 1 ? '${lines[1]} ${lines[0]}' : lines[0];
  final key = unorm
      .nfc(unorm.nfd(reading).replaceAll(_voicing, ''))
      .replaceAllMapped(
        _katakana,
        (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0x60),
      )
      .replaceAll('ー', '')
      .split('')
      .map((c) => _small[c] ?? c)
      .join()
      .replaceAllMapped(_digits, (m) {
        // Led by its length, a longer number sorts after a shorter one.
        final number = m[0]!.replaceFirst(RegExp(r'^0+(?=\d)'), '');
        return '${String.fromCharCode(0x30 + number.length.clamp(0, 40))}'
            '$number';
      })
      .trimLeft();
  final group = key.startsWith(_latin)
      ? 1
      : key.startsWith(_kana)
      ? 2
      : key.startsWith(_han)
      ? 3
      : key.startsWith(_letter)
      ? 4
      : 0;
  return '$group$key';
}

/// The heading a [sortKeyOf] key falls under.
String letterOf(String sortKey) => switch (sortKey[0]) {
  '0' => '#',
  '1' => sortKey[1].toUpperCase(),
  '2' => _rows.split('').lastWhere((row) => row.compareTo(sortKey[1]) <= 0),
  '3' => '漢',
  _ => String.fromCharCode(sortKey.runes.elementAt(1)),
};
