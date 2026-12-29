import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/model/repeat_mode.dart';
import 'package:nazuna/playback/queue.dart';

import '../support.dart';

void main() {
  final songs = [for (var i = 0; i < 20; i++) song('$i')];
  late PlayQueue queue;
  setUp(() => queue = PlayQueue(random: Random(7)));

  List<String> names() => [for (final e in queue.items) e.song.audioId];

  test('shuffle plays every song once before repeating any', () {
    queue
      ..setAll(songs, start: 4, shuffle: true)
      ..repeat = RepeatMode.all;
    expect(queue.current!.song.audioId, '4');
    for (var round = 0; round < 5; round++) {
      final heard = <String>{};
      for (var i = 0; i < songs.length; i++) {
        heard.add(queue.current!.song.audioId);
        final before = queue.current;
        final upcoming = queue.upcoming;
        queue.advance();
        expect(queue.current, upcoming);
        expect(queue.current, isNot(before));
      }
      expect(heard, hasLength(songs.length));
    }
  });

  test('songs added to the library join a shuffled queue unheard', () {
    queue.setAll(songs, shuffle: true, isLibrary: true);
    for (var i = 0; i < 10; i++) {
      queue.advance();
    }
    final heard = names().sublist(0, 11);
    final fresh = [for (var i = 20; i < 30; i++) song('$i')];
    queue.sync((s) => s, [...songs, ...fresh]);
    expect(names().sublist(0, 11), heard);
    expect(names().toSet(), hasLength(30));
    expect(names(), hasLength(30));
  });

  test('turning shuffle off returns to the list around the same song', () {
    queue.setAll(songs, start: 3, shuffle: true);
    queue
      ..advance()
      ..advance();
    final current = queue.current!.song.audioId;
    queue.shuffle = false;
    expect(names(), [for (final s in songs) s.audioId]);
    expect(queue.current!.song.audioId, current);
  });

  test('repeat modes decide what follows', () {
    queue.setAll(songs.sublist(0, 2), start: 1, shuffle: false);
    expect(queue.upcoming, isNull);
    expect(queue.advance(), isFalse);
    queue.repeat = RepeatMode.one;
    expect(queue.upcoming, queue.current);
    queue.repeat = RepeatMode.all;
    expect(queue.upcoming!.song.audioId, '0');
  });

  test('the songs near the current one come nearest first, up to the ends', () {
    List<String> near() => [for (final e in queue.near(3)) e.song.audioId];
    expect(near(), isEmpty);
    queue.setAll(songs, start: 10);
    expect(near(), ['10', '11', '9', '12', '8', '13', '7']);
    queue.jump(19);
    expect(near(), ['19', '18', '17', '16']);
    queue
      ..repeat = RepeatMode.all
      ..jump(0);
    expect(near(), ['0', '1', '19', '2', '18', '3', '17']);
    queue.jump(19);
    expect(near(), ['19', '0', '18', '1', '17', '2', '16']);
    queue.setAll(songs.sublist(0, 2));
    expect(near(), ['0', '1']);
    queue.setAll(songs.sublist(0, 1));
    expect(near(), ['0']);
    expect(queue.preceding, isNull);
  });

  test('a round prepared early does not begin with the last song', () {
    queue
      ..setAll(songs.sublist(0, 4), shuffle: true)
      ..repeat = RepeatMode.all;
    for (var i = 0; i < 200; i++) {
      final before = queue.current;
      queue
        ..near(3)
        ..advance();
      expect(queue.current, isNot(before));
    }
  });

  test('play next, add, move, and remove with undo', () {
    queue
      ..setAll(songs.sublist(0, 3), start: 1, shuffle: false)
      ..playNext([song('next')])
      ..add([song('last')]);
    expect(names(), ['0', '1', 'next', '2', 'last']);
    queue.move(4, 0);
    expect(names(), ['last', '0', '1', 'next', '2']);
    expect(queue.current!.song.audioId, '1');
    final putBack = queue.removeAt(2);
    expect(queue.current!.song.audioId, 'next');
    putBack();
    expect(names(), ['last', '0', '1', 'next', '2']);
  });

  test('a song put back into a shuffled queue keeps its original place', () {
    queue.setAll(songs, start: 4, shuffle: true);
    final shuffled = names();
    for (var i = 0; i < songs.length; i++) {
      queue.removeAt(i)();
    }
    expect(names(), shuffled);
    final original = [for (final s in songs) s.audioId];
    final putBack = queue.removeAt(0);
    queue.shuffle = false;
    putBack();
    expect(names(), original);
  });

  test('removed files leave the queue, except the one playing', () {
    queue.setAll(songs.sublist(0, 4), start: 2, shuffle: false);
    queue.sync((s) => s.audioId == '3' ? s : null, const []);
    expect(names(), ['2', '3']);
    expect(queue.index, 0);
  });
}
