// Goes through what people do in the app, and prints each frame that took too long.
// Run it with `flutter run --profile -d linux -t tool/frame_probe.dart`.
// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/main.dart' as app;
import 'package:nazuna/playback/player.dart';
import 'package:nazuna/ui/group_page.dart';
import 'package:nazuna/ui/jump_bar.dart';
import 'package:nazuna/ui/l10n.dart';
import 'package:nazuna/ui/page_opener.dart';
import 'package:nazuna/ui/player/lyrics_view.dart';
import 'package:nazuna/ui/player/queue_view.dart';
import 'package:nazuna/ui/player/seek_bar.dart';
import 'package:nazuna/ui/settings/settings_page.dart';
import 'package:nazuna/ui/shell.dart';
import 'package:nazuna/ui/song_menu.dart';
import 'package:nazuna/ui/song_row.dart';
import 'package:provider/provider.dart';

/// Only the actions with this in their name are measured.
const _only = String.fromEnvironment('only');

final _frames = <FrameTiming>[];
final _hands = LiveWidgetController(WidgetsBinding.instance);

Future<void> main() async {
  await app.main([]);
  SchedulerBinding.instance.addTimingsCallback(_frames.addAll);
  try {
    await _wait(6000);
    await _run();
  } on Object catch (e, stack) {
    print('PROBE failed: $e\n$stack');
  }
  print('PROBE done');
  // Android can lose what is printed right before the end
  await _wait(500);
  exit(0);
}

Future<void> _run() async {
  final shell = _hands.state<ShellState>(find.byType(Shell));
  final context = shell.context;
  final player = context.read<PlayerController>();
  final library = context.read<Library>();
  final settings = context.read<Settings>();
  final sheet = shell.sheet;
  final l10n = context.l10n;
  final size = _hands.getSize(find.byType(Shell));
  final songs = library.songs;
  final middle = size.center(Offset.zero);
  print(
    'PROBE ${size.width.round()}x${size.height.round()} at ${_rate.round()} Hz, ${songs.length} songs',
  );

  void open(Widget page) =>
      PageOpener.of(_hands.element(find.byType(SongRow).first))(page);
  Future<void> scroll({Finder? inside, int times = 4}) async {
    final at = inside == null
        ? Offset(size.width * 0.6, size.height * 0.5)
        : _hands.getCenter(inside);
    for (final way in [-1, 1]) {
      for (var i = 0; i < times; i++) {
        await _drag(at, Offset(0, way * size.height * 0.3), 120);
        await _wait(700);
      }
    }
  }

  Future<void> back() async {
    await _hands.state<NavigatorState>(find.byType(Navigator).last).maybePop();
    await _wait(700);
  }

  await player.pause();
  await _measure('nothing playing, nothing touched', () => _wait(4000));
  await _measure('scroll the songs', () => scroll(times: 8));
  await _measure('drag the scrollbar', () async {
    final bar = find.byType(JumpBar).hitTestable().first;
    final list = _hands.widget<JumpBar>(bar).controller!;
    // The thumb takes a press only while it shows
    list.jumpTo(1);
    await _wait(300);
    final thumb = _hands.getRect(bar).topRight + const Offset(-5, 24);
    final far = Offset(0, size.height * 0.5);
    await _drag(thumb, far, 1500);
    await _wait(200);
    await _drag(thumb + far, -far, 1500);
    list.jumpTo(0);
  });
  await _measure('go through the sections', () async {
    for (final section in [...Section.values.skip(1), Section.songs]) {
      final label = section.label(l10n);
      final tab = find.widgetWithText(Tab, label);
      if (tab.evaluate().isNotEmpty) {
        // The tabs scroll, and those out of view take no press
        await Scrollable.ensureVisible(_hands.element(tab), alignment: 0.5);
      }
      final name = find.text(label).hitTestable();
      if (name.evaluate().isEmpty) continue;
      await _hands.tap(name.first);
      await _wait(900);
    }
  });
  await _measure('type a search', () async {
    final field = _hands.state<EditableTextState>(
      find.byType(EditableText).hitTestable().first,
    );
    for (final text in ['s', 'st', 'sta', 'st', 's', '']) {
      field.userUpdateTextEditingValue(
        TextEditingValue(text: text),
        SelectionChangedCause.keyboard,
      );
      await _wait(350);
    }
  });
  await _measure('open an album, scroll, and go back', () async {
    for (final song in [songs[5], songs[40]]) {
      open(GroupPage.album(song.albumKey));
      await _wait(1000);
      await scroll(times: 1);
      await back();
    }
  });
  await _measure('open the settings, scroll, and go back', () async {
    open(const SettingsPage());
    await _wait(1000);
    await scroll(times: 2);
    await back();
  });
  await _measure('open and close a song menu', () async {
    for (var i = 0; i < 3; i++) {
      await _hands.tap(find.byType(SongMenuButton).hitTestable().first);
      await _wait(700);
      await _hands.tapAt(const Offset(4, 4));
      await _wait(700);
    }
  });

  Future<void> play() async {
    await player.playSongs(songs, start: 20);
    await _wait(3000);
  }

  await _measure('start a song', play);
  // Left out by the pattern, but what follows needs the music
  if (!player.playing) await play();
  await _measure('music plays, nothing touched', () => _wait(5000));
  await _measure('scroll the songs while music plays', scroll);

  // Clear of the seek bar in the middle of the wide layout
  final mini = Offset((size.width * 0.3).clamp(0, 290), size.height - 40);
  Future<void> swipe(Offset at, int way) async {
    final before = player.song;
    for (var i = 0; i < 5; i++) {
      final far = (size.width * 0.4).clamp(0, 300) * way;
      await _drag(at - Offset(far / 2, 0), Offset(far * 1.0, 0), 160);
      await _wait(1300);
    }
    if (player.song == before) throw StateError('the swipes changed no song');
  }

  await _measure(
    'swipe the mini player to the next song',
    () => swipe(mini, -1),
  );
  await _measure('swipe the mini player back', () => swipe(mini, 1));
  await _measure('open and close the player', () async {
    for (var i = 0; i < 5; i++) {
      sheet.expand();
      await _wait(1000);
      sheet.collapse();
      await _wait(1000);
    }
  });
  await _measure('drag the player open', () async {
    for (var i = 0; i < 4; i++) {
      await _drag(mini, Offset(0, -size.height * 0.4), 200);
      await _wait(1000);
      sheet.collapse();
      await _wait(1000);
    }
  });

  sheet
    ..page = PlayerPage.cover
    ..expand();
  await _wait(1500);
  await _measure('player open, nothing touched', () => _wait(5000));
  await _measure('swipe through the pages', () async {
    final cover = Offset(middle.dx, size.height * 0.35);
    for (final way in [-1, 1, 1, -1]) {
      await _drag(cover, Offset(way * size.width * 0.5, 0), 150);
      await _wait(1000);
    }
  });
  Future<void> changeSongs() async {
    for (var i = 0; i < 5; i++) {
      unawaited(player.next());
      await _wait(1300);
    }
  }

  await _measure('press next', changeSongs);
  await _measure('drag the seek bar', () async {
    final bar = _hands.getRect(find.byType(SeekBar).hitTestable().first);
    final from = Offset(bar.left + bar.width * 0.2, bar.center.dy);
    await _drag(from, Offset(bar.width * 0.6, 0), 1500);
    await _wait(1000);
  });
  await _measure('open, scroll, and close the queue', () async {
    sheet.page = PlayerPage.queue;
    await _wait(1200);
    await scroll(inside: find.byType(QueueView), times: 2);
    sheet.page = PlayerPage.cover;
    await _wait(800);
  });
  final sung = songs.indexWhere((s) => s.title == 'Alone');
  await player.playSongs(songs, start: sung < 0 ? 0 : sung);
  sheet.page = PlayerPage.lyrics;
  await _wait(2500);
  if (find.byType(LyricsView).evaluate().isEmpty) {
    print('PROBE   no lyrics to follow');
  } else {
    await _measure('follow the lyrics', () => _wait(10000));
    await _measure(
      'scroll the lyrics',
      () => scroll(inside: find.byType(LyricsView), times: 2),
    );
  }
  sheet.collapse();
  await _measure('change the song on the home page', changeSongs);
  open(const SettingsPage());
  await _wait(1000);
  await _hands.tap(find.byIcon(Icons.graphic_eq_rounded).hitTestable().first);
  await _wait(1000);
  await _measure('change the song on a page of settings', changeSongs);
  await back();
  await back();
  await _measure('switch between light and dark', () async {
    final was = settings.theme;
    for (final theme in [ThemeChoice.dark, ThemeChoice.light, was]) {
      settings.theme = theme;
      await _wait(1000);
    }
  });
  await player.pause();
}

double get _rate => PlatformDispatcher.instance.views.first.display.refreshRate;

Future<void> _wait(int ms) => Future.delayed(Duration(milliseconds: ms));

Future<void> _drag(Offset from, Offset by, int ms) =>
    _hands.timedDragFrom(from, by, Duration(milliseconds: ms), frequency: 240);

/// The time this process has used on all cores, or null where Linux doesn't tell.
Duration? _cpu() {
  final file = File('/proc/self/stat');
  if (!file.existsSync()) return null;
  // The name before the parenthesis may hold spaces
  final fields = file.readAsStringSync().split(') ').last.split(' ');
  return Duration(
    milliseconds: 10 * (int.parse(fields[11]) + int.parse(fields[12])),
  );
}

Future<void> _measure(String name, Future<void> Function() run) async {
  if (!name.contains(RegExp(_only))) return;
  await _wait(1200);
  final cpu = _cpu();
  final began = Timeline.now;
  Object? problem;
  try {
    await run();
  } on Object catch (e) {
    problem = e;
  }
  final ended = Timeline.now;
  final used = _cpu();
  // Timings arrive in batches of up to a second
  await _wait(1200);

  double at(FrameTiming f, FramePhase phase) =>
      f.timestampInMicroseconds(phase) / 1000;
  double ms(Duration d) => d.inMicroseconds / 1000;
  final frames = [
    for (final f in _frames)
      if (at(f, FramePhase.buildStart) >= began / 1000 &&
          at(f, FramePhase.buildStart) < ended / 1000)
        f,
  ];
  _frames.clear();
  final budget = 1000 / _rate;
  double longest(FrameTiming f) => [
    ms(f.buildDuration),
    ms(f.rasterDuration),
  ].reduce((a, b) => a > b ? a : b);
  final slow = [
    for (final f in frames)
      if (longest(f) > budget) f,
  ];
  // Gaps without a slow frame are rests between motions when long, and late frames when short
  var late = 0;
  for (var i = 1; i < frames.length; i++) {
    final gap =
        at(frames[i], FramePhase.vsyncStart) -
        at(frames[i - 1], FramePhase.vsyncStart);
    if (gap > budget * 1.5 && gap < budget * 6) late++;
  }
  final share = cpu == null || used == null
      ? ''
      : ', cpu ${((used - cpu).inMicroseconds / (ended - began) * 100).round()}%';
  final worst = frames.isEmpty
      ? ''
      : ', worst ${frames.map(longest).reduce((a, b) => a > b ? a : b).toStringAsFixed(1)} ms';
  print(
    'PROBE ${slow.isEmpty ? '  ' : '! '}$name: ${frames.length} frames, ${slow.length} slow, '
    '$late late$worst$share, ${ProcessInfo.currentRss >> 20} MB',
  );
  if (problem != null) print('PROBE   could not: $problem');
  // Logs cut long lines
  for (var i = 0; i < slow.length; i += 6) {
    print(
      'PROBE     ${[for (final f in slow.skip(i).take(6)) '${((at(f, FramePhase.buildStart) - began / 1000) / 1000).toStringAsFixed(2)}s ${ms(f.buildDuration).round()}+${ms(f.rasterDuration).round()}'].join(', ')}',
    );
  }
}
