import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/library/analysis.dart';
import 'package:nazuna/model/song.dart';
import 'package:nazuna/playback/analyzer.dart';
import 'package:path/path.dart' as p;

import '../support/data.dart';
import '../support/songs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String folder;
  late String cache;

  /// The files decoded, in this order.
  late List<String> decoded;

  setUp(() {
    folder = temporaryFolder().path;
    cache = p.join(folder, 'cache');
    decoded = [];
  });

  /// A song of two seconds, whose sound starts after the first.
  Song track(
    String audio, {
    String? file,
    Duration duration = const Duration(seconds: 2),
  }) => song(audio, path: p.join(folder, file ?? audio), duration: duration);

  void write(Song song) => File(song.path)
    ..createSync(recursive: true)
    ..writeAsStringSync(song.audioId);

  /// An analyzer of its own, as of the next run of the app.
  Analyzer open({Decode? decode}) {
    final analyzer = Analyzer(
      cache,
      decode: (path, out) async {
        decoded.add(p.basename(path));
        if (decode != null) return decode(path, out);
        File(out)
            .writeAsBytesSync(pcm([(1, 0), (1, 0.5)]).buffer.asUint8List());
      },
    );
    addTearDown(analyzer.dispose);
    return analyzer;
  }

  /// Waits until [analyzer] is through with [song], whatever came of it.
  Future<Analysis?> analyze(Analyzer analyzer, Song song) async {
    var told = false;
    void tell() => told = true;
    analyzer
      ..addListener(tell)
      ..want([song]);
    await until(() => told);
    analyzer.removeListener(tell);
    return analyzer.of(song);
  }

  test('tells where the sound of a song is, and how long it is', () async {
    final a = track('a.flac');
    write(a);
    late Sound sound;
    late Duration length;
    final analyzer = open()
      ..onAnalyzed = (_, found, time) => (sound, length) = (found, time);
    await analyze(analyzer, a);
    expect(sound.start, about(const Duration(seconds: 1)));
    expect(length, about(const Duration(seconds: 2)));
  });

  test('songs no longer wanted are left out', () async {
    final songs = [track('a.flac'), track('b.flac'), track('c.flac')];
    songs.forEach(write);
    final analyzer = open()..want(songs.sublist(0, 2));
    analyzer.want([songs.last]);
    await until(() => analyzer.of(songs.last) != null);
    expect(decoded, ['a.flac', 'c.flac']);
  });

  group('an analyzed song', () {
    setUp(() async {
      final a = track('a.flac');
      write(a);
      await analyze(open(), a);
      decoded.clear();
    });

    test('is known at once after a restart', () {
      expect(open().of(track('a.flac')), isNotNull);
    });

    test('is not decoded again under another name', () async {
      final moved = track('a.flac', file: 'moved.flac');
      File(track('a.flac').path).renameSync(moved.path);
      expect(open().of(moved), isNotNull);
    });

    test('leaves only its analysis behind', () {
      expect(Directory(cache).listSync(), hasLength(1));
    });

    test('is decoded again for where its sound is, if that is lost', () async {
      var known = false;
      final analyzer = open()
        ..needsSound = ((_) => !known)
        ..onAnalyzed = (_, _, _) => known = true;
      await analyze(analyzer, track('a.flac'));
      expect(known, isTrue);
    });

    test('is analyzed again when an older version did it', () async {
      final cached = Directory(cache).listSync().single as File;
      cached.writeAsBytesSync(cached.readAsBytesSync()..[3] = 0);
      expect(await analyze(open(), track('a.flac')), isNotNull);
      expect(decoded, ['a.flac']);
    });
  });

  test('a file that is away is analyzed once it is back', () async {
    final away = track('away.flac', file: 'disk/away.flac');
    final here = track('here.flac');
    write(here);
    final analyzer = open()..want([away, here]);
    await until(() => analyzer.of(here) != null);
    expect(analyzer.of(away), isNull);
    write(away);
    expect(await analyze(analyzer, away), isNotNull);
  });

  test('a FLAC file still being copied is left until it changes', () async {
    final copying = track('a.flac', duration: const Duration(minutes: 3));
    final other = track('b.flac');
    [copying, other].forEach(write);
    final heard = <String>[];
    final analyzer = open()
      ..onAnalyzed = ((song, _, _) => heard.add(song.audioId))
      ..want([copying, other]);
    await until(() => analyzer.of(other) != null);
    expect(analyzer.of(copying), isNull);
    expect(heard, ['b.flac']);

    analyzer.want([copying]);
    await pumpEventQueue();
    expect(decoded, ['a.flac', 'b.flac']);
  });

  test('a broken file is not tried again, even after a restart', () async {
    final broken = track('broken.flac');
    write(broken);
    Future<void> fail(String path, String out) async =>
        throw const FileSystemException('broken');
    expect(await analyze(open(decode: fail), broken), isNull);
    expect(await analyze(open(decode: fail), broken), isNull);
    expect(decoded, ['broken.flac']);
  });

  test('mpv decodes from a drive and from a network share', () async {
    final song = copyFixture('song.flac', p.join(folder, '100% #試聴.flac'));
    final share = '\\\\localhost\\${song[0]}\$${song.substring(2)}';
    for (final path in [song, share]) {
      final out = File(p.join(folder, 'out'));
      await decodeWithMpv(path, out.path);
      expect(out.lengthSync(), isPositive, reason: path);
      out.deleteSync();
    }
  }, testOn: 'windows');
}
