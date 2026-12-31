import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/settings_store.dart';
import 'package:nazuna/model/equalizer.dart';
import 'package:nazuna/model/loudness.dart';
import 'package:path/path.dart' as p;

void main() {
  test('a folder follows the nearest one that was set', () async {
    final settings = Settings();
    settings.setFolderIncluded('/s/anime', false);
    expect(settings.includesFolder('/s/anime/new/CDs'), isFalse);
    expect(settings.includesFolder('/s/anime2'), isTrue);
    settings.setFolderIncluded('/s/anime/ost', true);
    expect(settings.includesFolder('/s/anime/ost/1'), isTrue);
    expect(settings.includesFolder('/s/anime'), isFalse);
    await settings.settled;
    final again = Settings();
    await again.load();
    expect(again.includesFolder('/s/anime/ost'), isTrue);
    expect(again.includesFolder('/s/anime/other'), isFalse);
    again.setFolderIncluded('/s', true);
    expect(again.includesFolder('/s/anime/other'), isTrue);
  });

  test('what belongs to this device is not taken to another', () async {
    final settings = Settings()
      ..volume = 0
      ..unmuted = 0.25
      ..tagsRead = 7;
    await settings.settled;
    final again = Settings();
    await again.load();
    expect((again.unmuted, again.tagsRead), (0.25, 7));
    expect(again.portable.keys, isNot(contains('unmuted')));
    expect(again.portable.keys, isNot(contains('tagsRead')));
  });

  test('every setting to take along survives a restart', () async {
    final settings = Settings();
    final before = settings.portable;
    for (final change in <void Function(Settings)>[
      (s) => s.moveSection(0, 2),
      (s) => s.setHidden(Section.genres, true),
      (s) => s.setGrid(Section.albums, true),
      (s) => s.setGroupSort(Section.artists, GroupSort.songs),
      (s) => s.setGroupSort(Section.genres, GroupSort.songs),
      (s) => s.setGroupSort(Section.folders, GroupSort.songs),
      (s) => s.sort = SongSort.added,
      (s) => s.albumSort = AlbumSort.year,
      (s) => s.trayIcon = false,
      (s) => s.closeToTray = true,
      (s) => s.language = 'ja',
      (s) => s.theme = ThemeChoice.dark,
      (s) => s.pureBlack = true,
      (s) => s.seekBarStyle = SeekBarStyle.waveform,
      (s) => s.lyricsScale = 1.2,
      (s) => s.keepScreenOn = true,
      (s) => s.fades = true,
      (s) => s.skipSilence = true,
      (s) => s.checkForUpdates = false,
      (s) => s.floatingLocked = true,
      (s) => s.floatingSize = 26,
      (s) => s.floatingColor = 0xFFFFE082,
      (s) =>
          s.equalizer = Equalizer(on: true, gains: EqualizerPreset.bass.gains),
      (s) => s.replayGain = const ReplayGain(
        mode: ReplayGainMode.album,
        preamp: 3,
        untagged: -6,
        preventClipping: false,
      ),
    ]) {
      change(settings);
      // At once, as the next change would save this one too
      await settings.settled;
      final again = Settings();
      await again.load();
      expect(again.portable, settings.portable);
    }
    // One added later must be changed above as well
    for (final MapEntry(:key, :value) in before.entries) {
      expect(settings.portable[key], isNot(value), reason: key);
    }
  });

  test('the floating lyrics settings survive a restart', () async {
    final settings = Settings()
      ..floatingLyrics = true
      ..floatingLocked = true
      ..floatingPosition = (1, 0.25)
      ..floatingSize = 26
      ..floatingColor = 0xFFFFE082;
    await settings.settled;
    final again = Settings();
    await again.load();
    expect(again.floatingLyrics, isTrue);
    expect(again.floatingLocked, isTrue);
    expect(again.floatingPosition, (1.0, 0.25));
    expect(again.floatingSize, 26);
    expect(again.floatingColor, 0xFFFFE082);
    again.floatingColor = null;
    await again.settled;
    final following = Settings();
    await following.load();
    expect(following.floatingColor, isNull);
  });

  group('on the desktop', () {
    late Directory directory;
    late File file;
    setUp(() async {
      directory = await Directory.systemTemp.createTemp('settings');
      file = File(p.join(directory.path, 'shared_preferences.json'));
    });
    tearDown(() => directory.delete(recursive: true));

    Future<Settings> open() async {
      final settings = Settings(SettingsFile(file.path));
      await settings.load();
      return settings;
    }

    test(
      'settings survive a restart, with only what was changed in the file',
      () async {
        // As shared_preferences left it
        await file.writeAsString('{"theme":"dark","folders":["/s"],"later":1}');
        final settings = await open();
        expect(settings.theme, ThemeChoice.dark);
        expect(settings.folders, ['/s']);
        settings
          ..language = 'ja'
          ..setFolders(null)
          ..volume = 0.3
          ..volume = 0.5;
        await settings.settled;
        expect(jsonDecode(await file.readAsString()), {
          'theme': 'dark',
          'later': 1,
          'language': 'ja',
          'volume': 0.5,
        });
        final again = await open();
        expect(
          (again.language, again.folders, again.volume),
          ('ja', null, 0.5),
        );
        expect(directory.listSync(), hasLength(1));
      },
    );

    test(
      'a failed write leaves the file as it was, and is tried again',
      () async {
        final settings = await open();
        settings.language = 'ja';
        await settings.settled;
        final blocked = await Directory('${file.path}.part').create();
        settings.fades = true;
        await settings.settled;
        expect((await open()).fades, isFalse);
        expect((await open()).language, 'ja');
        await blocked.delete();
        await settings.settled;
        expect((await open()).fades, isTrue);
      },
    );

    test('a damaged file is kept aside', () async {
      for (final content in <List<int>>[
        [],
        [0xff, 0xfe],
        utf8.encode('[]'),
      ]) {
        await file.writeAsBytes(content);
        expect((await open()).theme, ThemeChoice.system);
        expect(file.existsSync(), isFalse);
        final aside = File('${file.path}.damaged');
        expect(await aside.readAsBytes(), content);
      }
    });
  });
}
