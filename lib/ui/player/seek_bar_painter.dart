import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode;

import '../../data/settings.dart';
import '../../library/analysis.dart';
import '../../playback/player.dart';
import '../tokens.dart';

class SeekBarPainter extends CustomPainter {
  SeekBarPainter({
    required this.player,
    required this.style,
    required this.progress,
    required this.grip,
    required this.shapes,
    required this.ink,
    required this.accent,
    required Listenable repaint,
  }) : super(repaint: Listenable.merge([repaint, grip]));

  final PlayerController player;
  final SeekBarStyle Function() style;

  /// How much of the song is played, or would be where the bar is held.
  final double Function() progress;

  /// How far the bar is held, from 0 to 1.
  final ValueListenable<double> grip;
  final SeekBarShapes shapes;
  final Color ink;

  /// Shows what is played where the bar has no colors of its own.
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final analysis = player.analysis;
    final total = player.duration.inMicroseconds;
    final sound = player.sound;
    final span = sound == null || total == 0
        ? (start: 0.0, end: 1.0)
        : (
            start: (sound.start.inMicroseconds / total).clamp(0.0, 1.0),
            end: (sound.end.inMicroseconds / total).clamp(0.0, 1.0),
          );
    final grip = this.grip.value;
    final left = _Bar.gripped / 2;
    final right = size.width - _Bar.gripped / 2;
    double xOf(double fraction) => left + (right - left) * fraction;
    final x = xOf(progress());
    final from = xOf(span.start), to = xOf(span.end);
    final y = size.height / 2;
    final handle = math.min(_Bar.handleHeight, size.height);
    if (sound != null) _paintSilence(canvas, size, from, to);
    final style = analysis == null || total == 0
        ? SeekBarStyle.plain
        : this.style();
    switch (style) {
      case SeekBarStyle.plain:
        _paintLine(
          canvas,
          y,
          from,
          to,
          x,
          ui.lerpDouble(_Bar.line, _Bar.gripped, grip)!,
        );
      case SeekBarStyle.moodbar:
        final columns = shapes._mood = _Moodbar.of(
          shapes._mood,
          analysis: analysis!,
          from: from,
          to: to,
          width: size.width,
        );
        if (to <= from) return;
        final strip = RRect.fromLTRBR(
          from,
          y - _Bar.track / 2,
          to,
          y + _Bar.track / 2,
          const Radius.circular(_Bar.track / 2),
        );
        canvas
          ..save()
          ..clipRRect(strip);
        _clearForHandle(canvas, size, x, grip);
        canvas
          ..translate(0, y - _Bar.track / 2)
          ..scale(1, _Bar.track)
          ..drawVertices(columns.vertices, BlendMode.dst, Paint())
          ..restore();
        _paintHandle(canvas, x, y, handle, grip);
      case SeekBarStyle.waveform || SeekBarStyle.coloredWaveform:
        final waveform = shapes._waveform = _Waveform.of(
          shapes._waveform,
          analysis: analysis!,
          from: from,
          to: to,
          left: left,
          right: right,
        );
        final colored = style == SeekBarStyle.coloredWaveform;
        canvas.save();
        // The colors are what the bars show, so a slider's handle marks the position, standing out of all of them.
        if (colored) _clearForHandle(canvas, size, x, grip);
        waveform.paint(
          canvas,
          size,
          x: x,
          tallest: handle - _Bar.gap * 2,
          colored: colored,
          played: accent,
          rest: _faded(colored ? ink : accent),
        );
        canvas.restore();
        if (colored) _paintHandle(canvas, x, y, handle, grip);
    }
  }

  /// The skipped ends, as a faint line as thin as a waveform's bars.
  void _paintSilence(Canvas canvas, Size size, double from, double to) {
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = _Bar.bar
      ..color = _faded(ink);
    final y = size.height / 2;
    const inset = _Bar.bar / 2, gap = _Bar.gap;
    if (from - gap > inset) {
      canvas.drawLine(Offset(inset, y), Offset(from - gap, y), paint);
    }
    if (to + gap < size.width - inset) {
      canvas.drawLine(
        Offset(to + gap, y),
        Offset(size.width - inset, y),
        paint,
      );
    }
  }

  /// Material 3 Expressive's linear progress indicator: the part played, a gap, and the rest.
  void _paintLine(
    Canvas canvas,
    double y,
    double from,
    double to,
    double x,
    double stroke,
  ) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    final rest = math.max(x, from) + stroke + Space.xs;
    if (rest < to) {
      canvas.drawLine(
        Offset(rest, y),
        Offset(to, y),
        paint..color = _faded(accent),
      );
    }
    canvas.drawLine(
      Offset(from, y),
      Offset(x.clamp(from, to), y),
      paint..color = accent,
    );
  }

  /// Material 3's slider handle, which narrows while held.
  double _handleWidth(double grip) =>
      ui.lerpDouble(_Bar.handle, _Bar.heldHandle, grip)!;

  /// Leaves the slider's gap on each side of the handle at [x].
  void _clearForHandle(Canvas canvas, Size size, double x, double grip) {
    final half = _handleWidth(grip) / 2 + _Bar.gap;
    canvas.clipRect(
      Rect.fromLTRB(x - half, -1, x + half, size.height + 1),
      clipOp: ui.ClipOp.difference,
    );
  }

  void _paintHandle(
    Canvas canvas,
    double x,
    double y,
    double height,
    double grip,
  ) {
    final width = _handleWidth(grip);
    canvas.drawRRect(
      RRect.fromLTRBR(
        x - width / 2,
        y - height / 2,
        x + width / 2,
        y + height / 2,
        Radius.circular(width / 2),
      ),
      Paint()..color = ink,
    );
  }

  /// What is still to play, in a faded [ink].
  Color _faded(Color ink) => ink.withValues(alpha: 0.24);

  @override
  bool shouldRepaint(SeekBarPainter oldDelegate) => true;
}

/// The shapes of the bar kept from one frame to the next, as they only change with the song and the width.
class SeekBarShapes {
  _Waveform? _waveform;
  _Moodbar? _mood;

  void dispose() => _mood?.dispose();
}

/// The sizes of the bar's styles.
abstract final class _Bar {
  /// Material 3 Expressive's linear progress indicator, thin and thick.
  static const line = Space.xs;
  static const gripped = Space.s;

  /// Material 3's slider: its track, its handle and the handle while held, and the gap between them.
  static const track = Space.l;
  static const handle = 4.0;
  static const heldHandle = 2.0;
  static const handleHeight = 44.0;
  static const gap = 6.0;

  /// A waveform's bars, half of each step.
  static const step = Space.xs;
  static const bar = step / 2;
}

/// The moodbar's color at [fraction] of the song.
Color _moodAt(Analysis analysis, double fraction) {
  final i = analysis.sliceAt(fraction);
  final mood = analysis.mood;
  return Color.from(
    alpha: 1,
    red: mood[3 * i],
    green: mood[3 * i + 1],
    blue: mood[3 * i + 2],
  );
}

/// The moodbar at one width, a column of color per pixel, from 0 to 1 high.
class _Moodbar {
  _Moodbar._(this._key, this.vertices);

  static _Moodbar of(
    _Moodbar? last, {
    required Analysis analysis,
    required double from,
    required double to,
    required double width,
  }) {
    final key = (analysis, from, to, width);
    if (last != null && last._key == key) return last;
    last?.dispose();
    final positions = <Offset>[];
    final colors = <Color>[];
    final mood = analysis.mood;
    int sliceAt(double x) => analysis.sliceAt(x / width);

    for (var x = from.floorToDouble(); x < to; x++) {
      final a = sliceAt(x), b = math.max(a, sliceAt(x + 1) - 1);
      var r = 0.0, g = 0.0, bl = 0.0;
      for (var i = a; i <= b; i++) {
        r += mood[3 * i];
        g += mood[3 * i + 1];
        bl += mood[3 * i + 2];
      }
      final n = b - a + 1;
      final color = Color.from(
        alpha: 1,
        red: r / n,
        green: g / n,
        blue: bl / n,
      );
      // Overlaps the next column, so no seam shows between them
      final left = x, right = x + 1.5;
      positions.addAll([
        Offset(left, 0),
        Offset(right, 0),
        Offset(left, 1),
        Offset(right, 0),
        Offset(right, 1),
        Offset(left, 1),
      ]);
      for (var k = 0; k < 6; k++) {
        colors.add(color);
      }
    }
    return _Moodbar._(
      key,
      ui.Vertices(VertexMode.triangles, positions, colors: colors),
    );
  }

  final Object _key;
  final ui.Vertices vertices;

  void dispose() => vertices.dispose();
}

/// The bars of a waveform at one width, which only change with the song.
class _Waveform {
  _Waveform._(this._key, this._rects, this._colors);

  static _Waveform of(
    _Waveform? last, {
    required Analysis analysis,
    required double from,
    required double to,
    required double left,
    required double right,
  }) {
    final key = (analysis, from, to, left, right);
    if (last != null && last._key == key) return last;
    final levels = analysis.levels;
    final span = right - left;
    // The slice under a point of the bar
    int sliceAt(double x) => analysis.sliceAt((x - left) / span);

    final rects = <(double, double)>[];
    final colors = <Color>[];
    for (
      var x = (from / _step).ceilToDouble() * _step;
      x + _width <= to;
      x += _step
    ) {
      final a = sliceAt(x - (_step - _width) / 2);
      final b = sliceAt(x + _width + (_step - _width) / 2);
      var sum = 0.0;
      for (var i = a; i <= b; i++) {
        sum += levels[i];
      }
      rects.add((x, sum / (b - a + 1)));
      colors.add(_moodAt(analysis, (x + _width / 2 - left) / span));
    }
    return _Waveform._(key, rects, colors);
  }

  static const _step = _Bar.step, _width = _Bar.bar;

  final Object _key;

  /// Each bar's left edge and level.
  final List<(double, double)> _rects;
  final List<Color> _colors;

  /// Bars [colored] by the moodbar, whatever is played, or else in [played] and [rest] on each side of [x], which cuts through the bar it is on.
  void paint(
    Canvas canvas,
    Size size, {
    required double x,
    required double tallest,
    required bool colored,
    required Color played,
    required Color rest,
  }) {
    void bars({required bool past}) {
      final paint = Paint();
      for (final (i, (left, level)) in _rects.indexed) {
        if (!colored && (past ? left >= x : left + _width <= x)) continue;
        final height = math.max(_width, level * tallest);
        paint.color = colored ? _colors[i] : (past ? played : rest);
        canvas.drawRRect(
          RRect.fromLTRBR(
            left,
            (size.height - height) / 2,
            left + _width,
            (size.height + height) / 2,
            const Radius.circular(_width / 2),
          ),
          paint,
        );
      }
    }

    if (colored) return bars(past: true);
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(x, 0, size.width, size.height));
    bars(past: false);
    canvas
      ..restore()
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, x, size.height));
    bars(past: true);
    canvas.restore();
  }
}
