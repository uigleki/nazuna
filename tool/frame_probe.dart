// Plays through the motions that must never drop a frame, and prints how long
// the frames took. Run with `flutter run --profile -t tool/frame_probe.dart`.
// ignore_for_file: avoid_print

import 'dart:developer';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:nazuna/main.dart' as app;
import 'package:nazuna/ui/app_scope.dart';
import 'package:nazuna/ui/jump_bar.dart';
import 'package:nazuna/ui/shell.dart';

const _tick = Duration(milliseconds: 4);

final _frames = <FrameTiming>[];

Future<void> main() async {
  await app.main();
  SchedulerBinding.instance.addTimingsCallback(_frames.addAll);
  await _wait(6000);

  Element? shell;
  void find(Element e) =>
      e.widget is Shell ? shell = e : e.visitChildElements(find);
  WidgetsBinding.instance.rootElement!.visitChildElements(find);
  final state = (shell! as StatefulElement).state as ShellState;
  final player = shell!.app.player;
  final library = shell!.app.library;
  final view = PlatformDispatcher.instance.views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  // Android shows what is printed in logcat, but not stdout.
  print(
    '${size.width}x${size.height} at ${view.display.refreshRate} Hz, ${library.songs.length} songs',
  );

  Future<void> drag(Offset from, Offset to, int ms) => _drag(from, to, ms);
  final middle = Offset(size.width * 0.6, size.height * 0.75);
  final up = Offset(size.width * 0.6, size.height * 0.2);

  await _measure('scroll songs', () async {
    for (var i = 0; i < 8; i++) {
      await drag(middle, up, 120);
      await _wait(700);
    }
  });
  // Covers already seen come from memory.
  await _measure('scroll songs back', () async {
    for (var i = 0; i < 8; i++) {
      await drag(up, middle, 120);
      await _wait(700);
    }
  });

  ScrollPosition? list;
  RenderBox? bar;
  void findBar(Element e) {
    if (list == null && e.widget is JumpBar) {
      list = (e.widget as JumpBar).controller!.position;
      bar = e.findRenderObject()! as RenderBox;
    }
    e.visitChildElements(findBar);
  }

  shell!.visitChildElements(findBar);
  final thumb = bar!.localToGlobal(Offset(bar!.size.width - 5, 24));
  final bottom = Offset(thumb.dx, size.height * 0.75);
  await _measure('drag the scrollbar', () async {
    // The thumb takes a press only while it shows.
    list!.jumpTo(0);
    list!.jumpTo(1);
    await _wait(300);
    await drag(thumb, bottom, 1500);
    await _wait(300);
    await drag(bottom, thumb, 1500);
  });
  list!.jumpTo(0);

  final timed = library.songs.indexWhere((s) => s.title == 'Alone');
  await player.playSongs(library.songs, start: timed < 0 ? 0 : timed);
  await _wait(2500);
  final mini = Offset(size.width * 0.3, size.height - 40);
  await _measure('open and close the player', () async {
    for (var i = 0; i < 6; i++) {
      await drag(mini, Offset(mini.dx, size.height * 0.5), 140);
      await _wait(900);
      state.sheet.collapse();
      await _wait(900);
    }
  });
  state.sheet.expand();
  await _wait(1500);
  await _measure('follow lyrics', () => _wait(12000));
  exit(0);
}

Future<void> _wait(int ms) => Future.delayed(Duration(milliseconds: ms));

var _pointer = 900;

Future<void> _drag(Offset from, Offset to, int ms) async {
  final pointer = ++_pointer;
  final clock = Stopwatch()..start();
  final start = SchedulerBinding.instance.currentSystemFrameTimeStamp;
  void send(PointerEvent e) => GestureBinding.instance.handlePointerEvent(e);
  send(PointerDownEvent(pointer: pointer, position: from, timeStamp: start));
  var last = from;
  while (clock.elapsedMilliseconds < ms) {
    await Future<void>.delayed(_tick);
    final t = (clock.elapsedMilliseconds / ms).clamp(0.0, 1.0);
    final at = Offset.lerp(from, to, t)!;
    send(
      PointerMoveEvent(
        pointer: pointer,
        position: at,
        delta: at - last,
        timeStamp: start + clock.elapsed,
      ),
    );
    last = at;
  }
  send(
    PointerUpEvent(
      pointer: pointer,
      position: last,
      timeStamp: start + clock.elapsed,
    ),
  );
}

Future<void> _measure(String name, Future<void> Function() run) async {
  await _wait(1200);
  final began = Timeline.now;
  await run();
  final ended = Timeline.now;
  // Timings arrive in batches of up to a second.
  await _wait(1200);
  int start(FrameTiming f) => f.timestampInMicroseconds(FramePhase.buildStart);
  final frames = [
    for (final f in _frames)
      if (start(f) >= began && start(f) < ended) f,
  ];
  _frames.clear();
  String row(String label, Duration Function(FrameTiming) of) {
    final ms = [for (final f in frames) of(f).inMicroseconds / 1000]..sort();
    if (ms.isEmpty) return '$label: no frames';
    String at(double q) =>
        ms[(q * (ms.length - 1)).round()].toStringAsFixed(1).padLeft(5);
    final good = ms.where((t) => t <= 8.3).length / ms.length * 100;
    return '  $label  p50 ${at(0.5)}  p90 ${at(0.9)}  p99 ${at(0.99)}  '
        'max ${at(1)}  within 8.3 ms: ${good.toStringAsFixed(1)}%';
  }

  // Longer gaps are rests between motions.
  final gaps = [
    for (var i = 1; i < frames.length; i++)
      (start(frames[i]) - start(frames[i - 1])) / 1000,
  ].where((g) => g < 100).toList();
  final late = gaps.where((g) => g > 12.5).length;
  final rate = gaps.isEmpty
      ? 0
      : 1000 * gaps.length / gaps.reduce((a, b) => a + b);
  print(
    '$name: ${frames.length} frames, $late late, '
    '${rate.toStringAsFixed(0)} fps while moving',
  );
  print(row('build ', (f) => f.buildDuration));
  print(row('raster', (f) => f.rasterDuration));
}
