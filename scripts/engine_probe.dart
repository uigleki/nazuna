// Plays two files back to back through the real engine, for recording.
// Run with NAZUNA_PROBE=a.flac:b.flac, NAZUNA_GAIN=1:0.5 to set gains, and NAZUNA_SPEED=1.5 for another speed.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:nazuna/playback/engine.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox());
  final [a, b] = Platform.environment['NAZUNA_PROBE']!.split(':');
  final [ga, gb] = (Platform.environment['NAZUNA_GAIN'] ?? '1:1')
      .split(':')
      .map(double.parse)
      .toList();
  final engine = await MpvEngine.create();
  engine.advanced.listen((t) => stdout.writeln('advanced $t'));
  engine.failed.listen((e) => stdout.writeln('failed $e'));
  engine.ended.listen((_) async {
    stdout.writeln('ended');
    await Future<void>.delayed(const Duration(seconds: 1));
    exit(0);
  });
  await engine.setSpeed(
    double.parse(Platform.environment['NAZUNA_SPEED'] ?? '1'),
  );
  await engine.load(EngineItem(token: 1, path: a, gain: ga), play: true);
  await engine.setNext(EngineItem(token: 2, path: b, gain: gb));
}
