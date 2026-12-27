import 'package:lpinyin/lpinyin.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

final _accents = RegExp('[̀-ͯ]');
final _han = RegExp(r'\p{Script=Han}', unicode: true);
final _repeated = RegExp(r'(\p{Script=Han})々', unicode: true);
final _katakana = RegExp('[\u30A1-\u30F6]');
final _kana = RegExp('([\u3041-\u3096])([ぁぃぅぇぉゃゅょ]?)ー*');
final _hangul = RegExp('[\uAC00-\uD7A3]');
final _doubled = RegExp('っ+([a-z]?)');

Map<String, String> _table(String pairs) {
  final parts = pairs.trim().split(RegExp(r'\s+'));
  return {for (var i = 0; i < parts.length; i += 2) parts[i]: parts[i + 1]};
}

final _hiragana = _table('''
あ a い i う u え e お o か ka き ki く ku け ke こ ko
が ga ぎ gi ぐ gu げ ge ご go さ sa し shi す su せ se そ so
ざ za じ ji ず zu ぜ ze ぞ zo た ta ち chi つ tsu て te と to
だ da ぢ ji づ zu で de ど do な na に ni ぬ nu ね ne の no
は ha ひ hi ふ fu へ he ほ ho ば ba び bi ぶ bu べ be ぼ bo
ぱ pa ぴ pi ぷ pu ぺ pe ぽ po ま ma み mi む mu め me も mo
や ya ゆ yu よ yo ら ra り ri る ru れ re ろ ro
わ wa ゐ i ゑ e を wo ん n ゔ vu
ぁ a ぃ i ぅ u ぇ e ぉ o ゃ ya ゅ yu ょ yo ゎ wa ゕ ka ゖ ke
''');

/// The kana that merge with each small one.
/// Any other is only drawn out by it.
const _joins = {
  'ぁ': 'ふゔつくぐ',
  'ぃ': 'ふゔつくぐうてで',
  'ぅ': 'とど',
  'ぇ': 'ふゔつくぐうしちじぢい',
  'ぉ': 'ふゔつくぐう',
  'ゃ': 'きぎしじちぢにひびぴみりふゔてで',
  'ゅ': 'きぎしじちぢにひびぴみりふゔてで',
  'ょ': 'きぎしじちぢにひびぴみりふゔてで',
};

final _letters = _table('''
ß ss æ ae œ oe ø o đ d ð d þ th ł l ħ h ı i ŋ ng
α a β b γ g δ d ε e ζ z η i θ th ι i κ k λ l μ m ν n ξ x ο o π p
ρ r σ s ς s τ t υ y φ f χ ch ψ ps ω o
а a б b в v г g д d е e ж zh з z и i к k л l м m н n о o п p
р r с s т t у u ф f х kh ц ts ч ch ш sh щ shch ы y э e ю yu я ya
і i є ye ґ g
''')..addAll(const {'ъ': '', 'ь': ''});
final _letter = RegExp('[${_letters.keys.join()}]');

const _initials = [
  'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's', 'ss', '', 'j', //
  'jj', 'ch', 'k', 't', 'p', 'h',
];
const _vowels = [
  'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', 'wae', 'oe', //
  'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i',
];
const _finals = [
  '', 'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'k', 'm', 'l', 'l', 'l', //
  'p', 'l', 'm', 'p', 'p', 't', 't', 'ng', 't', 't', 'k', 't', 'p', 't',
];

/// Punctuation that a plain keyboard has only one of.
final _punctuation = {
  "'": RegExp('[\u2018\u2019\u201A\u201B\u02B9\u02BC\u2032\u00B4`]'),
  '"': RegExp('[\u201C-\u201F\u2033]'),
  '-': RegExp('[\u2010-\u2015\u2212]'),
  '~': RegExp('[\u301C\u223C]'),
};

/// Folds case, width, accents, and the ways to write quotes and dashes.
/// Kana voicing marks are kept, because they tell letters apart rather than accent them.
String fold(String text) {
  // First, as an acute accent by itself would become one over a space
  var folded = text;
  for (final MapEntry(key: plain, value: others) in _punctuation.entries) {
    folded = folded.replaceAll(others, plain);
  }
  return unorm.nfkc(unorm.nfkd(folded).replaceAll(_accents, '').toLowerCase());
}

/// Spells [folded] text with the letters a plain keyboard has.
/// Kanji are always spelled as pinyin, because their Japanese reading cannot be told from the characters alone.
String toLatin(String folded) => _spell(
  _han.hasMatch(folded)
      ? PinyinHelper.getPinyinE(_repeat(folded), separator: '').toLowerCase()
      : folded,
);

/// The ways to spell [folded] text with kanji as [toLatin] does, the likeliest first, each also with only the first letter of each kanji.
/// A dictionary of a few words can't tell every reading from its context, and none tells it in names.
/// Empty without any kanji.
List<({String latin, String initials})> readings(String folded) {
  if (!_han.hasMatch(folded)) return const [];
  final text = _repeat(folded);
  const between = '\u0000';
  // One for each code unit
  final likely = PinyinHelper.getPinyinE(
    text,
    separator: between,
  ).toLowerCase().split(between);
  if (likely.length != text.length) {
    return [
      (
        latin: _spell(likely.join()),
        initials: _spell(PinyinHelper.getShortPinyin(text).toLowerCase()),
      ),
    ];
  }
  final others = [
    for (final (i, sound) in likely.indexed)
      if (_han.hasMatch(text[i]))
        for (final other in PinyinHelper.convertToPinyinArray(
          ChineseHelper.convertToSimplifiedChinese(text[i]),
          PinyinFormat.WITHOUT_TONE,
        ))
          if (other != sound) (i, other),
  ];
  final spellings = [likely];
  for (final (i, sound) in others) {
    spellings.addAll([
      // Several in the same text only while they are few, as they multiply
      for (final sounds
          in spellings.length < _mostReadings ? List.of(spellings) : [likely])
        if (sounds[i] == likely[i]) List.of(sounds)..[i] = sound,
    ]);
  }
  return [
    for (final sounds in spellings)
      (
        latin: _spell(sounds.join()),
        initials: _spell(
          [
            for (final (i, sound) in sounds.indexed)
              _han.hasMatch(text[i]) && sound.isNotEmpty ? sound[0] : sound,
          ].join(),
        ),
      ),
  ];
}

/// Beyond this many, only one kanji at a time is read another way.
const _mostReadings = 16;

String _repeat(String text) =>
    text.replaceAllMapped(_repeated, (m) => '${m[1]}${m[1]}');

String _spell(String text) => text
    .replaceAllMapped(
      _katakana,
      (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0x60),
    )
    .replaceAllMapped(_kana, (m) => _syllable(m[1]!, m[2]!))
    .replaceAllMapped(_doubled, (m) => '${m[1] == 'c' ? 't' : m[1]}${m[1]}')
    .replaceAllMapped(_hangul, (m) {
      final at = m[0]!.codeUnitAt(0) - 0xAC00;
      return _initials[at ~/ 588] + _vowels[at % 588 ~/ 28] + _finals[at % 28];
    })
    .replaceAllMapped(_letter, (m) => _letters[m[0]]!);

String _syllable(String kana, String small) {
  final sound = _hiragana[kana];
  if (sound == null) return '$kana$small';
  if (small.isEmpty) return sound;
  final ending = _hiragana[small]!;
  if (!(_joins[small] ?? '').contains(kana)) return sound + ending;
  final stem = switch (kana) {
    'う' => 'w',
    'い' => 'y',
    'く' => 'kw',
    'ぐ' => 'gw',
    _ => sound.substring(0, sound.length - 1),
  };
  final palatal = const {'sh', 'ch', 'j'}.contains(stem);
  return stem + (palatal && ending.length > 1 ? ending.substring(1) : ending);
}
