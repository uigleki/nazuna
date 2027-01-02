import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/model/song.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:path/path.dart' as p;

import '../support/data.dart';
import '../support/fakes.dart';
import '../support/songs.dart';

void main() {
  late FakeChannel channel;
  late Settings settings;

  /// What the system answers to each call.
  late Map<String, Object?> answers;

  setUp(() {
    answers = {};
    channel = FakeChannel('nazuna/platform', (call) => answers[call.method]);
    settings = Settings();
  });

  List<String> called() => [for (final call in channel.calls) call.method];

  for (final (what, choose) in <(String, void Function(Settings))>[
    ('choosing other folders', (s) => s.setFolders(['/other'])),
    ('leaving a folder out', (s) => s.setFolderIncluded('/music/x', false)),
  ]) {
    test('$what asks for a scan', () async {
      final platform = DesktopPlatform(settings, '/music');
      final scan = expectLater(platform.changes, emits(null));
      choose(settings);
      await scan;
    });
  }

  test('other settings ask for no scan', () async {
    DesktopPlatform(
      settings,
      '/music',
    ).changes.listen((_) => fail('asked for a scan'));
    settings.language = 'en';
    await pumpEventQueue();
  });

  group('on the desktop', () {
    late DesktopPlatform platform;
    setUp(() => platform = DesktopPlatform(settings, '/music'));

    group('closing the window', () {
      test('quits once all is saved', () async {
        platform.beforeQuit = () async {
          expect(called(), isNot(contains('quit')));
        };
        await channel.receive('closing');
        expect(called(), ['quit']);
      });

      test('quits even if saving fails', () async {
        platform.beforeQuit = () => throw const FileSystemException('full');
        await expectLater(platform.quit(), throwsException);
        expect(called(), ['quit']);
      });

      test('keeps the app in the tray when set to', () async {
        settings.closeToTray = true;
        await channel.receive('closing');
        expect(called(), ['hide']);
      });
    });

    group('the folders', () {
      test('are the one for music until others are picked', () {
        expect(platform.folders, ['/music']);
      });

      test('come back when removing one is undone', () {
        settings.setFolders(['/a', '/b']);
        final undo = platform.removeFolder('/a');
        expect(platform.folders, ['/b']);
        undo();
        expect(platform.folders, ['/a', '/b']);
      });

      test('are the one for music again once all are removed', () {
        settings.setFolders(['/a']);
        platform.removeFolder('/a');
        expect(platform.folders, ['/music']);
      });
    });

    group('a file another app opens', () {
      late String folder;
      late Song known;

      setUp(() async {
        folder = temporaryFolder().path;
        copyFixture('song.flac', p.join(folder, 'music/song.flac'));
        final music = p.join(folder, 'music');
        known = (await scanned(memoryDatabase(), music)).songs.single;
      });

      Future<OpenedFile> open(String path) async {
        platform.open([path]);
        return (await platform.opened.first).single;
      }

      test('is the song of that path', () async {
        expect((await open(known.path)).matches(known), isTrue);
      });

      test('is the song that a link leads to', () async {
        final link = Link(p.join(folder, 'link'))
          ..createSync(p.join(folder, 'music'));
        final file = await open(p.join(link.path, 'song.flac'));
        expect(file.matches(known), isTrue);
      });

      test('is not another song of the same size', () async {
        final copy = copyFixture('song.flac', p.join(folder, 'copy.flac'));
        expect((await open(copy)).matches(known), isFalse);
      });
    });

    group('the lyrics beside a song', () {
      Future<String?> read(String? name) {
        final folder = temporaryFolder().path;
        if (name != null) {
          File(p.join(folder, name)).writeAsStringSync('夜空');
        }
        return platform.sidecarLyrics(
          song('a', path: p.join(folder, 'a.flac')),
        );
      }

      test('have its name', () async => expect(await read('a.lrc'), '夜空'));

      test('may end in upper case', () async {
        expect(await read('a.LRC'), '夜空');
      });

      test('are none without a file', () async {
        expect(await read(null), isNull);
      });
    });
  });

  group('on Android', () {
    late AndroidPlatform platform;
    setUp(() => platform = AndroidPlatform(settings));

    group('the music', () {
      setUp(
        () => answers['music'] = [
          '/s/Music/b.flac', '/s/Music/a.mp3', //
          '/s/Music/cover.jpg', '/s/Voice/memo.m4a',
        ],
      );

      test('is every audio file the system knows', () async {
        final request = await platform.request(const {});
        expect(request.files, [
          '/s/Music/a.mp3', '/s/Music/b.flac', '/s/Voice/memo.m4a', //
        ]);
      });

      test('leaves out the folders turned off, which still show', () async {
        settings.setFolderIncluded('/s/Voice', false);
        final request = await platform.request(const {});
        expect(request.files, ['/s/Music/a.mp3', '/s/Music/b.flac']);
        expect(platform.foundFolders, {'/s/Music': 2, '/s/Voice': 1});
      });

      test('can not be seen without the permission', () async {
        answers['music'] = null;
        await expectLater(
          platform.request(const {}),
          throwsA(isA<NoPermission>()),
        );
      });

      test('is scanned again when it changes', () async {
        final scan = expectLater(platform.changes, emits(null));
        await channel.receive('musicChanged');
        await scan;
      });
    });

    group('a file another app opens', () {
      Future<OpenedFile> open({int? size}) async {
        answers['takeOpened'] = {'name': 'a.flac', 'size': size};
        await channel.receive('opened');
        return (await platform.opened.first).single;
      }

      final there = song('a', path: '/s/Music/a.flac');

      test('is known by its name', () async {
        final file = await open();
        expect(file.matches(there), isTrue);
        expect(file.matches(song('b', path: '/s/Music/b.flac')), isFalse);
      });

      test('is not one of another size', () async {
        final file = await open(size: there.size + 1);
        expect(file.matches(there), isFalse);
      });
    });

    group('the language', () {
      test('is that of the system for the app', () async {
        answers['appLanguage'] = 'ja,en';
        await platform.followAppLanguage();
        expect(settings.language, 'ja');
      });

      test('is given to the system when the user changes it', () async {
        answers['appLanguage'] = '';
        await platform.followAppLanguage();
        settings.language = 'zh';
        expect(channel.last('setAppLanguage'), {'tag': 'zh'});
      });

      test('follows one chosen in the settings of the system', () async {
        answers['appLanguage'] = '';
        await platform.followAppLanguage();
        answers['appLanguage'] = 'ja';
        await channel.receive('languageChanged');
        expect(settings.language, 'ja');
        expect(called(), isNot(contains('setAppLanguage')));
      });

      test('is kept by the app where the system keeps none', () async {
        settings.language = 'ja';
        await platform.followAppLanguage();
        expect(settings.language, 'ja');
        settings.language = 'zh';
        expect(called(), isNot(contains('setAppLanguage')));
      });
    });

    group('the lyrics beside a song', () {
      final there = song('a', path: '/s/Music/a.flac');

      test('are not looked for until a folder is chosen', () async {
        expect(await platform.sidecarLyrics(there), isNull);
        expect(called(), isEmpty);
      });

      test('are read from the folder chosen', () async {
        settings.lyricsTree = 'tree';
        answers['lyricsFile'] = utf8.encode('夜空');
        expect(await platform.sidecarLyrics(there), '夜空');
        expect(channel.last('lyricsFile'), {
          'tree': 'tree',
          'path': '/s/Music/a.lrc',
        });
      });
    });
  });
}
