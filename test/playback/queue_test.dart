import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/model/repeat_mode.dart';
import 'package:nazuna/playback/queue.dart';

import '../support/songs.dart';

void main() {
  final songs = [for (var i = 0; i < 20; i++) song('$i')];
  final sorted = [for (final s in songs) s.title];
  late PlayQueue queue;
  setUp(() => queue = PlayQueue(random: Random(7)));

  List<String> titles() => [for (final e in queue.items) e.song.title];
  String current() => queue.current!.song.title;

  group('shuffle', () {
    test('starts with the song chosen', () {
      queue.setAll(songs, start: 4, shuffle: true);
      expect(current(), '4');
    });

    test('plays every song once before repeating any', () {
      queue
        ..setAll(songs, shuffle: true)
        ..repeat = RepeatMode.all;
      for (var round = 0; round < 3; round++) {
        final heard = <String>{};
        for (final _ in songs) {
          heard.add(current());
          queue.advance();
        }
        expect(heard, hasLength(songs.length));
      }
    });

    test('goes on to the song it announced, also into the next round', () {
      queue
        ..setAll(songs, shuffle: true)
        ..repeat = RepeatMode.all;
      for (var i = 0; i < 2 * songs.length; i++) {
        final upcoming = queue.upcoming;
        queue.advance();
        expect(queue.current, upcoming);
      }
    });

    test('begins no round with the song that ended the last', () {
      queue
        ..setAll(songs.sublist(0, 4), shuffle: true)
        ..repeat = RepeatMode.all;
      for (var i = 0; i < 200; i++) {
        final before = queue.current;
        queue
          // Looking ahead prepares the next round
          ..near(3)
          ..advance();
        expect(queue.current, isNot(before));
      }
    });

    test('turned off returns to the list around the same song', () {
      queue
        ..setAll(songs, start: 3, shuffle: true)
        ..advance()
        ..advance();
      final before = current();
      queue.shuffle = false;
      expect(titles(), sorted);
      expect(current(), before);
    });
  });

  group('what follows the last song', () {
    setUp(() => queue.setAll(songs.sublist(0, 2), start: 1, shuffle: false));

    test('is nothing without repeat', () {
      expect(queue.upcoming, isNull);
      expect(queue.advance(), isFalse);
    });

    test('is the same song when it repeats', () {
      queue.repeat = RepeatMode.one;
      expect(queue.upcoming, queue.current);
    });

    test('is the first when all repeat', () {
      queue.repeat = RepeatMode.all;
      expect(queue.upcoming!.song.title, '0');
    });
  });

  group('the songs near the current one', () {
    List<String> near() => [for (final e in queue.near(3)) e.song.title];

    test('come nearest first', () {
      queue.setAll(songs, start: 10);
      expect(near(), ['10', '11', '9', '12', '8', '13', '7']);
    });

    test('stop at the ends', () {
      queue.setAll(songs, start: 19);
      expect(near(), ['19', '18', '17', '16']);
    });

    test('go around when all repeat', () {
      queue
        ..setAll(songs)
        ..repeat = RepeatMode.all;
      expect(near(), ['0', '1', '19', '2', '18', '3', '17']);
    });

    test('are each there once in a short queue', () {
      queue
        ..setAll(songs.sublist(0, 2))
        ..repeat = RepeatMode.all;
      expect(near(), ['0', '1']);
    });

    test('are none in an empty queue', () => expect(near(), isEmpty));
  });

  group('editing', () {
    setUp(() => queue.setAll(songs.sublist(0, 3), start: 1, shuffle: false));

    test('puts songs to play next behind the current one', () {
      queue.playNext([song('next')]);
      expect(titles(), ['0', '1', 'next', '2']);
    });

    test('puts songs added at the end', () {
      queue.add([song('last')]);
      expect(titles(), ['0', '1', '2', 'last']);
    });

    test('keeps the current song as others move past it', () {
      queue.move(2, 0);
      expect(titles(), ['2', '0', '1']);
      expect(current(), '1');
    });

    test('goes on to the next song when the current one is removed', () {
      queue.removeAt(1);
      expect(current(), '2');
    });

    test('puts a removed song back where it was', () {
      queue.removeAt(1)();
      expect(titles(), ['0', '1', '2']);
    });

    test('puts a song back into the shuffled order', () {
      queue.setAll(songs, shuffle: true);
      final shuffled = titles();
      for (var i = 0; i < songs.length; i++) {
        queue.removeAt(i)();
      }
      expect(titles(), shuffled);
    });

    test('puts a song back in its original place after a shuffle', () {
      queue.setAll(songs, start: 4, shuffle: true);
      final putBack = queue.removeAt(0);
      queue.shuffle = false;
      putBack();
      expect(titles(), sorted);
    });
  });

  group('when the library changes', () {
    test('songs new to it join its shuffled queue among those to come', () {
      queue.setAll(songs, shuffle: true, isLibrary: true);
      for (var i = 0; i < 10; i++) {
        queue.advance();
      }
      final heard = titles().sublist(0, 11);
      final added = [for (var i = 20; i < 30; i++) song('$i')];
      queue.sync((s) => s, added);
      expect(titles().sublist(0, 11), heard);
      expect(
        titles(),
        unorderedEquals([...sorted, for (final s in added) s.title]),
      );
    });

    test('songs new to it leave any other queue alone', () {
      queue
        ..setAll(songs)
        ..sync((s) => s, [song('new')]);
      expect(titles(), sorted);
    });

    test('songs gone from it leave, except the one playing', () {
      queue
        ..setAll(songs.sublist(0, 4), start: 2, shuffle: false)
        ..sync((s) => s.title == '3' ? s : null, const []);
      expect(titles(), ['2', '3']);
      expect(current(), '2');
    });
  });
}
