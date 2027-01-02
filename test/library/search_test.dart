import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/search.dart';
import 'package:nazuna/library/song_group.dart';

import '../support/songs.dart';

void main() {
  for (final (query, title) in const [
    // Case, width, and accents
    ('CAFÉ', 'Café Del Mar'),
    ('cafe del', 'Café Del Mar'),
    ('life', 'ＬＩＦＥ'),
    ('ｌｉｆｅ', 'ＬＩＦＥ'),
    ('ダーク', 'ﾀﾞｰｸ'),
    // Quotes and dashes of a keyboard, and the ones in print
    ("don't", 'Don’t Stop'),
    ('don’t', "Don't Stop"),
    ('"heroes"', '“Heroes”'),
    ('a-b', 'A–B'),
    // Pinyin, and its initials
    ('yinghuochong', '夜、萤火虫和你'),
    ('snjxh', '所念皆星河'),
    ('yeni', '夜に駆ける'),
    // Each reading of a character, whether simplified or not
    ('zhangda', '长大'),
    ('changda', '长大'),
    ('zd', '长大'),
    ('cd', '长大'),
    ('shanyichun', '单依纯'),
    ('zengyike', '曾轶可'),
    ('huanzhu', '还珠格格'),
    ('hzgg', '還珠格格'),
    // Letters in order, with some left out
    ('cafdm', 'Café Del Mar'),
  ]) {
    test('"$query" finds $title', () {
      expect(searchSongs([song(title)], query), hasLength(1));
    });
  }

  for (final (query, title) in const [
    ('ターク', 'ﾀﾞｰｸ'),
    ('ablc', 'ABC'),
    ('snjhx', '所念皆星河'),
  ]) {
    test('"$query" does not find $title', () {
      expect(searchSongs([song(title)], query), isEmpty);
    });
  }

  test('words may be of the title and the artist', () {
    final songs = [song('所念皆星河', artist: 'CMJ'), song('星河')];
    expect(searchSongs(songs, 'xinghe cmj'), [songs.first]);
  });

  test('songs with only the letters come after those with the word', () {
    final songs = [song('Alone', artist: 'Alan Walker'), song('Walking')];
    expect(searchSongs(songs, 'walk').map((s) => s.title), [
      'Walking', 'Alone', //
    ]);
  });

  test('groups are found by what else they are known by', () {
    final album = SongGroup('所念皆星河', [song('a', artist: 'CMJ')]);
    final other = SongGroup('Night', [song('b')]);
    List<SongGroup> found(String query) => searchGroups(
      [album, other],
      query,
      also: (group) => group.songs.first.artist,
    );
    expect(found('snjxh'), [album]);
    expect(found('cmj'), [album]);
    expect(found('none'), isEmpty);
  });

  for (final (text, latin) in const [
    ('ツギハギスタッカート', 'tsugihagisutakkato'),
    ('ティアドロップス', 'tiadoroppusu'),
    ('しゃちょう', 'shachou'),
    ('マッチ', 'matchi'),
    ('きょう', 'kyou'),
    ('フェ', 'fe'),
    ('ウィンク', 'winku'),
    ('イェーイ', 'yei'),
    ('クァ', 'kwa'),
    ('だぃすき', 'daisuki'),
    ('もぅ', 'mou'),
    ('ヴァイオリン', 'vaiorin'),
    ('さよなら', 'sayonara'),
    ('人々', 'renren'),
    ('한국', 'hanguk'),
    ('Straße', 'strasse'),
    ('βios', 'bios'),
  ]) {
    test('$text is spelled $latin', () {
      expect(searchKey([text]).split('\n'), contains(latin));
    });
  }

  test('a long name keeps only some of its many spellings', () {
    final spellings = searchKey(['重' * 100]).split('\n');
    expect(spellings.length, lessThan(300));
  });
}
