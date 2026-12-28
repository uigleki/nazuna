import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/library/ordering.dart';
import 'package:nazuna/library/search.dart';
import 'package:nazuna/library/song_group.dart';
import 'package:nazuna/library/sort.dart';
import 'package:nazuna/model/loudness.dart';
import 'package:nazuna/model/song.dart';

void main() {
  group('search', () {
    Song tagged(String title, {String artist = ''}) => Song(
      id: 1,
      audioId: title,
      path: '/$title',
      size: 0,
      modified: DateTime.utc(2026),
      title: title,
      artist: artist,
      artists: [artist],
      album: '',
      albumArtist: '',
      genres: const [],
      languages: const [],
      track: 0,
      disc: 0,
      date: '',
      duration: Duration.zero,
      loudness: const Loudness(),
      cover: null,
      search: searchKey([title, artist]),
      sortKey: sortKeyOf(title),
      added: 0,
    );

    final songs = [
      tagged('夜、萤火虫和你', artist: 'AniFace'),
      tagged('Café Del Mar'),
      tagged('ＬＩＦＥ'),
      tagged('ﾀﾞｰｸ'),
      tagged('所念皆星河', artist: 'CMJ'),
      tagged('夜に駆ける'),
    ];
    List<String> find(String q) =>
        searchSongs(songs, q).map((s) => s.title).toList();

    test('ignores case, width, and accents', () {
      expect(find('cafe del'), ['Café Del Mar']);
      expect(find('CAFÉ'), ['Café Del Mar']);
      expect(find('life'), ['ＬＩＦＥ']);
      expect(find('ｌｉｆｅ'), ['ＬＩＦＥ']);
      expect(find('ダーク'), ['ﾀﾞｰｸ']);
      expect(find('ターク'), isEmpty);
    });

    test('sorts groups by their number of songs, and equal ones by name', () {
      final groups = [
        SongGroup('A', [songs[0]]),
        SongGroup('B', [songs[1], songs[2]]),
        SongGroup('C', [songs[3]]),
      ];
      expect(sortGroups(groups, GroupSort.name).groups, groups);
      expect(
        [for (final g in sortGroups(groups, GroupSort.songs).groups) g.name],
        ['B', 'A', 'C'],
      );
    });

    test('finds groups by their name or what else they are known by', () {
      final albums = [
        SongGroup('所念皆星河', [songs[4]]),
        SongGroup('Night', [songs[5]]),
      ];
      List<String> found(String q) => [
        for (final g in searchGroups(
          albums,
          q,
          also: (g) => g.songs.first.artist,
        ))
          g.name,
      ];
      expect(found('snjxh'), ['所念皆星河']);
      expect(found('cmj'), ['所念皆星河']);
      expect(found('nigh'), ['Night']);
      expect(found('none'), isEmpty);
    });

    test('finds letters typed in order with some left out, after the rest', () {
      final more = [
        ...songs,
        tagged('Alone', artist: 'Alan Walker'),
        tagged('Walking'),
      ];
      List<String> loose(String q) =>
          searchSongs(more, q).map((s) => s.title).toList();
      expect(loose('alwk'), ['Alone']);
      expect(loose('walk'), ['Walking', 'Alone']);
      expect(loose('cafdm'), ['Café Del Mar']);
      expect(loose('yeni'), ['夜に駆ける']);
      expect(filter(more, 'alwk', (s) => s.search), [6]);
    });

    test('finds Chinese by pinyin and by initials', () {
      expect(find('yinghuochong'), ['夜、萤火虫和你']);
      expect(find('snjxh'), ['所念皆星河']);
      expect(find('xinghe cmj'), ['所念皆星河']);
      expect(find('夜'), hasLength(2));
      expect(find('yeni'), ['夜に駆ける']);
    });

    test('finds characters by each of their readings', () {
      for (final (title, queries) in const [
        ('长大', ['zhangda', 'changda', 'zd', 'cd']),
        ('单依纯', ['shanyichun', 'syc']),
        ('曾轶可', ['zengyike', 'zyk']),
        ('还珠格格', ['huanzhu', 'hzgg']),
        ('還珠格格', ['huanzhu', 'hzgg']),
        ('音乐', ['yinyue']),
      ]) {
        for (final query in queries) {
          expect(
            searchSongs([tagged(title)], query),
            hasLength(1),
            reason: '$title by $query',
          );
        }
      }
      // Every combination of them would be thousands
      final long = searchKey(['重' * 100]);
      expect(long.split('\n').length, lessThan(300));
    });

    test('finds curly quotes and long dashes by those of a keyboard', () {
      final odd = [tagged('Don’t Stop'), tagged('“Heroes”'), tagged('A–B')];
      List<String> found(String q) =>
          searchSongs(odd, q).map((s) => s.title).toList();
      expect(found("don't"), ['Don’t Stop']);
      expect(found('don’t'), ['Don’t Stop']);
      expect(found('"heroes"'), ['“Heroes”']);
      expect(found('a-b'), ['A–B']);
      expect(searchSongs([tagged("Don't")], 'don’t'), hasLength(1));
    });

    test('spells other scripts with plain letters', () {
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
        expect(searchKey([text]).split('\n'), contains(latin));
      }
    });
  });

  group('sorting', () {
    test('files every script under the letters that spell it', () {
      final names = [
        'さよなら', '夢笑顔', '海棠仙', 'Hello', 'Éclair', 'βios', '한국', //
        'Track 10', 'Track 2', '10', '9', 'Øre', 'Борис',
      ]..sort((a, b) => sortKeyOf(a).compareTo(sortKeyOf(b)));
      expect(
        [for (final n in names) '${letterOf(sortKeyOf(n))} $n'],
        [
          '# 9', '# 10', 'B βios', 'B Борис', 'E Éclair', 'H 海棠仙', //
          'H 한국', 'H Hello', 'M 夢笑顔', 'O Øre', 'S さよなら',
          'T Track 2', 'T Track 10',
        ],
      );
    });

    test('puts a name before the longer ones that start with it', () {
      final names = ['Hello Again', 'Hello 2', 'Hello!', '你好吗', '你好', 'Hello']
        ..sort((a, b) => sortKeyOf(a).compareTo(sortKeyOf(b)));
      expect(names, ['Hello', 'Hello 2', 'Hello Again', 'Hello!', '你好', '你好吗']);
    });

    test('copes with empty, symbol, and multi-line names', () {
      expect(letterOf(sortKeyOf('')), '#');
      expect(letterOf(sortKeyOf('「打上花火」')), '#');
      expect(letterOf(sortKeyOf('A\nB')), 'A');
      expect(letterOf(sortKeyOf('っ')), '#');
    });
  });
}
