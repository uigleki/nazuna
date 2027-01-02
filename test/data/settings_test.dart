import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/model/equalizer.dart';
import 'package:nazuna/model/loudness.dart';

void main() {
  late Settings settings;
  setUp(() => settings = Settings());

  /// What the next run of the app finds.
  Future<Settings> reloaded() async {
    await settings.settled;
    final next = Settings();
    await next.load();
    return next;
  }

  group('a folder', () {
    test('is included until it is left out', () {
      expect(settings.includesFolder('/s/anime'), isTrue);
      settings.setFolderIncluded('/s/anime', false);
      expect(settings.includesFolder('/s/anime'), isFalse);
    });

    test('follows the nearest above it that was set', () {
      settings
        ..setFolderIncluded('/s/anime', false)
        ..setFolderIncluded('/s/anime/ost', true);
      expect(settings.includesFolder('/s/anime/new/CDs'), isFalse);
      expect(settings.includesFolder('/s/anime/ost/1'), isTrue);
    });

    test('is not taken for one whose name it starts with', () {
      settings.setFolderIncluded('/s/anime', false);
      expect(settings.includesFolder('/s/anime2'), isTrue);
    });

    test('decides anew for all inside it when it is set', () {
      settings
        ..setFolderIncluded('/s/anime', false)
        ..setFolderIncluded('/s', true);
      expect(settings.includesFolder('/s/anime'), isTrue);
    });

    test('stays as it was set after a restart', () async {
      settings
        ..setFolderIncluded('/s/anime', false)
        ..setFolderIncluded('/s/anime/ost', true);
      final next = await reloaded();
      expect(next.includesFolder('/s/anime'), isFalse);
      expect(next.includesFolder('/s/anime/ost'), isTrue);
    });
  });

  test('one section always stays visible', () {
    for (final section in Section.values) {
      settings.setHidden(section, true);
    }
    expect(settings.visibleSections, [Section.values.last]);
  });

  test('what belongs to this device is kept, but not taken along', () async {
    settings
      ..setFolders(['/music'])
      ..volume = 0.5
      ..unmuted = 0.25
      ..tagsRead = 7
      ..playerPage = PlayerPage.lyrics
      ..floatingLyrics = true
      ..floatingPosition = (1, 0.25);
    final next = await reloaded();
    expect(next.folders, ['/music']);
    expect((next.volume, next.unmuted, next.tagsRead), (0.5, 0.25, 7));
    expect(next.playerPage, PlayerPage.lyrics);
    expect(next.floatingLyrics, isTrue);
    expect(next.floatingPosition, (1.0, 0.25));
    expect(next.portable, Settings().portable);
  });

  group('a restart keeps and another device gets', () {
    /// How to change each setting to take along.
    final changes = <String, void Function(Settings)>{
      'order': (s) => s.moveSection(0, 2),
      'hidden': (s) => s.setHidden(Section.genres, true),
      'grids': (s) => s.setGrid(Section.albums, true),
      'artistsSort': (s) => s.setGroupSort(Section.artists, GroupSort.songs),
      'genresSort': (s) => s.setGroupSort(Section.genres, GroupSort.songs),
      'foldersSort': (s) => s.setGroupSort(Section.folders, GroupSort.songs),
      'sort': (s) => s.sort = SongSort.added,
      'albumSort': (s) => s.albumSort = AlbumSort.year,
      'trayIcon': (s) => s.trayIcon = false,
      'closeToTray': (s) => s.closeToTray = true,
      'language': (s) => s.language = 'ja',
      'theme': (s) => s.theme = ThemeChoice.dark,
      'pureBlack': (s) => s.pureBlack = true,
      'seekBarStyle': (s) => s.seekBarStyle = SeekBarStyle.waveform,
      'lyricsScale': (s) => s.lyricsScale = 1.2,
      'keepScreenOn': (s) => s.keepScreenOn = true,
      'fades': (s) => s.fades = true,
      'skipSilence': (s) => s.skipSilence = true,
      'checkForUpdates': (s) => s.checkForUpdates = false,
      'floatingLyrics.locked': (s) => s.floatingLocked = true,
      'floatingLyrics.size': (s) => s.floatingSize = 26,
      'floatingLyrics.color': (s) => s.floatingColor = 0xFFFFE082,
      'equalizer.on': (s) => s.equalizer = const Equalizer(on: true),
      'equalizer.gains': (s) =>
          s.equalizer = Equalizer(gains: EqualizerPreset.bass.gains),
      'replayGain.mode': (s) =>
          s.replayGain = const ReplayGain(mode: ReplayGainMode.album),
      'replayGain.preamp': (s) => s.replayGain = const ReplayGain(preamp: 3),
      'replayGain.untagged': (s) =>
          s.replayGain = const ReplayGain(untagged: -6),
      'replayGain.preventClipping': (s) =>
          s.replayGain = const ReplayGain(preventClipping: false),
    };

    test('every setting listed here', () {
      expect(changes.keys.toSet(), settings.portable.keys.toSet());
    });

    for (final MapEntry(key: name, value: change) in changes.entries) {
      test(name, () async {
        final before = settings.portable[name];
        change(settings);
        final value = settings.portable[name];
        expect(value, isNot(before));
        expect((await reloaded()).portable[name], value);
        final other = Settings()..restore(settings.portable);
        expect(other.portable[name], value);
      });
    }
  });

  test('a color for the floating lyrics can be given up again', () async {
    settings.floatingColor = 0xFFFFE082;
    await settings.settled;
    settings.floatingColor = null;
    expect((await reloaded()).floatingColor, isNull);
  });
}
