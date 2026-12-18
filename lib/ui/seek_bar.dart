import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode, Springs;

import '../data/settings.dart';
import '../library/analysis.dart';
import '../playback/player.dart';
import 'app_scope.dart';
import 'l10n.dart';
import 'motion.dart';
import 'theme.dart';

/// The progress bar, which also seeks.
class SeekBar extends StatefulWidget {
  const SeekBar({
    super.key,
    required this.player,
    this.stroke = 5,
    this.inlineTimes = false,
  });

  final PlayerController player;
  final double stroke;

  /// Puts the times at the ends instead of below.
  final bool inlineTimes;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> with TickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late final _grip = SpringValue(this, spring: Springs.bouncy, tolerance: 0.01);
  final _frame = ValueNotifier(0);
  double? _scrub;
  Color _ink = const Color(0x00000000);
  bool _light = false;
  _Waveform? _waveform;
  _Moodbar? _mood;
  late final Settings _settings = context.app.settings;

  PlayerController get _player => widget.player;

  double get _progress {
    final total = _player.duration.inMicroseconds;
    if (_scrub != null) return _scrub!;
    return total == 0
        ? 0
        : (_player.position.inMicroseconds / total).clamp(0.0, 1.0);
  }

  @override
  void initState() {
    super.initState();
    _player.addListener(_update);
    _settings.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  void _update() {
    if (_player.playing && !_ticker.isActive) {
      _ticker.start();
    } else if (!_player.playing && _ticker.isActive) {
      _ticker.stop();
    }
    _frame.value++;
  }

  void _tick(Duration _) => _frame.value++;

  void _scrubTo(double x, double width) {
    setState(() => _scrub = (x / width).clamp(0.0, 1.0));
    _grip.to(1);
    _update();
  }

  void _release() {
    final scrub = _scrub;
    if (scrub == null) return;
    _player.seek(_player.duration * scrub);
    _cancel();
  }

  void _cancel() {
    setState(() => _scrub = null);
    _grip.to(0);
    _update();
  }

  void _nudge(int seconds) =>
      _player.seek(_player.position + Duration(seconds: seconds));

  @override
  void dispose() {
    _player.removeListener(_update);
    _settings.removeListener(_update);
    _mood?.dispose();
    _ticker.dispose();
    _grip.dispose();
    _frame.dispose();
    super.dispose();
  }

  Widget _time(bool end) => _TimeText(
    frame: _frame,
    text: () =>
        formatDuration(end ? _player.duration : _player.duration * _progress),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    _ink = context.onPlayer;
    _light = theme.brightness == Brightness.light;
    final bar = Semantics(
      slider: true,
      label: context.l10n.position,
      value: formatDuration(_player.duration * _progress),
      increasedValue: context.l10n.forward10,
      decreasedValue: context.l10n.back10,
      onIncrease: () => _nudge(10),
      onDecrease: () => _nudge(-10),
      child: LayoutBuilder(
        builder: (context, box) => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _scrubTo(d.localPosition.dx, box.maxWidth),
            onTapUp: (_) => _release(),
            onTapCancel: _cancel,
            onHorizontalDragStart: (d) =>
                _scrubTo(d.localPosition.dx, box.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _scrubTo(d.localPosition.dx, box.maxWidth),
            onHorizontalDragEnd: (_) => _release(),
            child: CustomPaint(
              size: Size(box.maxWidth, 28),
              painter: _BarPainter(this),
            ),
          ),
        ),
      ),
    );
    if (widget.inlineTimes) {
      return Row(
        spacing: 10,
        children: [
          SizedBox(
            width: 40,
            child: Align(alignment: Alignment.centerRight, child: _time(false)),
          ),
          Expanded(child: RepaintBoundary(child: bar)),
          SizedBox(width: 40, child: _time(true)),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(child: bar),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [_time(false), _time(true)],
          ),
        ),
      ],
    );
  }
}

/// Rebuilds only when the text it shows changes.
class _TimeText extends StatefulWidget {
  const _TimeText({required this.frame, required this.text});

  final Listenable frame;
  final String Function() text;

  @override
  State<_TimeText> createState() => _TimeTextState();
}

class _TimeTextState extends State<_TimeText> {
  late String _text = widget.text();

  @override
  void initState() {
    super.initState();
    widget.frame.addListener(_update);
  }

  void _update() {
    final text = widget.text();
    if (text != _text) setState(() => _text = text);
  }

  @override
  void dispose() {
    widget.frame.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(
      _text,
      style: TextStyle(
        fontSize: 12,
        color: context.onPlayerDim,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.state)
    : super(repaint: Listenable.merge([state._frame, state._grip]));

  final _SeekBarState state;

  @override
  void paint(Canvas canvas, Size size) {
    final player = state._player;
    final settings = state._settings;
    final analysis = player.analysis;
    final total = player.duration.inMicroseconds;
    final sound = player.sound;
    final span = sound == null || total == 0
        ? (start: 0.0, end: 1.0)
        : (
            start: (sound.start.inMicroseconds / total).clamp(0.0, 1.0),
            end: (sound.end.inMicroseconds / total).clamp(0.0, 1.0),
          );
    final grip = state._grip.value;
    final stroke = state.widget.stroke;
    final left = stroke / 2;
    final right = size.width - stroke / 2;
    double xOf(double fraction) => left + (right - left) * fraction;
    final x = xOf(state._progress);
    final from = xOf(span.start), to = xOf(span.end);
    final y = size.height / 2;
    if (sound != null) _paintSilence(canvas, size, from, to);
    final style = analysis == null || total == 0
        ? SeekBarStyle.plain
        : settings.seekBarStyle;
    switch (style) {
      case SeekBarStyle.plain:
        _paintLine(canvas, y, from, to, x, stroke * (1 + 0.5 * grip));
      case SeekBarStyle.moodbar:
        _paintMood(canvas, size, analysis!, total, from, to, x, stroke, grip);
      case SeekBarStyle.waveform || SeekBarStyle.coloredWaveform:
        final waveform = state._waveform = _Waveform.of(
          state._waveform,
          analysis: analysis!,
          total: total,
          from: from,
          to: to,
          left: left,
          right: right,
        );
        final colored = style == SeekBarStyle.coloredWaveform;
        final tallest = (size.height - 4) * (1 + 0.15 * grip) * 0.87;
        canvas.save();
        // The colors are what the bars show, so a pointer marks the position,
        // in a shape no bar has.
        if (colored) _clearForPointer(canvas, size, x);
        waveform.paint(
          canvas,
          size,
          x: x,
          tallest: tallest,
          colored: colored,
          played: state._ink,
          rest: _faded(state._ink),
        );
        canvas.restore();
        if (colored) _paintPointer(canvas, size, x);
    }
  }

  /// The skipped ends, as a thin, faint line.
  void _paintSilence(Canvas canvas, Size size, double from, double to) {
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..color = state._ink.withValues(alpha: state._light ? 0.22 : 0.18);
    final y = size.height / 2;
    const inset = 2.0, gap = 4.0;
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
    final rest = math.max(x, from) + stroke * 1.8;
    if (rest < to) {
      canvas.drawLine(
        Offset(rest, y),
        Offset(to, y),
        paint..color = _faded(state._ink),
      );
    }
    canvas.drawLine(
      Offset(from, y),
      Offset(x.clamp(from, to), y),
      paint..color = state._ink,
    );
  }

  void _paintMood(
    Canvas canvas,
    Size size,
    Analysis analysis,
    int total,
    double from,
    double to,
    double x,
    double stroke,
    double grip,
  ) {
    if (to <= from) return;
    final thick = stroke * 2 * (1 + 0.6 * grip);
    final y = size.height / 2;
    final strip = RRect.fromLTRBR(
      from,
      y - thick / 2,
      to,
      y + thick / 2,
      Radius.circular(thick / 2),
    );
    final columns = state._mood = _Moodbar.of(
      state._mood,
      analysis: analysis,
      total: total,
      from: from,
      to: to,
      width: size.width,
    );
    canvas
      ..save()
      ..clipRRect(strip);
    _clearForHandle(canvas, size, x);
    canvas
      ..translate(0, y - thick / 2)
      ..scale(1, thick)
      ..drawVertices(columns.vertices, BlendMode.dst, Paint())
      ..restore();
    _paintHandle(canvas, x, y, thick);
  }

  static const _handle = 4.0;

  /// Leaves a gap on each side of the handle at [x], as Material 3 sliders
  /// do.
  void _clearForHandle(Canvas canvas, Size size, double x) {
    const gap = 4.0;
    canvas.clipRect(
      Rect.fromLTRB(
        x - _handle / 2 - gap,
        -1,
        x + _handle / 2 + gap,
        size.height + 1,
      ),
      clipOp: ui.ClipOp.difference,
    );
  }

  static const _arrowWidth = 12.0, _arrowHeight = 7.0, _line = 2.5;

  Path _pointer(Size size, double x, {double grow = 0}) {
    final half = _arrowWidth / 2 + grow;
    return Path()
      ..moveTo(x - half, -grow)
      ..lineTo(x + half, -grow)
      ..lineTo(x, _arrowHeight + grow * 1.6)
      ..close()
      ..addRRect(
        RRect.fromLTRBR(
          x - _line / 2 - grow,
          0,
          x + _line / 2 + grow,
          size.height,
          Radius.circular(_line / 2 + grow),
        ),
      );
  }

  /// Leaves a gap around the pointer at [x].
  void _clearForPointer(Canvas canvas, Size size, double x) => canvas.clipPath(
    Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      _pointer(size, x, grow: 2.5),
    ),
  );

  /// A line through the waveform, capped with an arrow as in audio editors.
  void _paintPointer(Canvas canvas, Size size, double x) => canvas.drawPath(
    _pointer(size, x),
    Paint()
      ..color = state._ink
      ..isAntiAlias = true,
  );

  /// A rounded handle standing out of a shape [thick] high.
  void _paintHandle(Canvas canvas, double x, double y, double thick) =>
      canvas.drawRRect(
        RRect.fromLTRBR(
          x - _handle / 2,
          y - thick / 2 - 7,
          x + _handle / 2,
          y + thick / 2 + 7,
          const Radius.circular(_handle / 2),
        ),
        Paint()..color = state._ink,
      );

  /// What is still to play, in a faded [ink].
  Color _faded(Color ink) => ink.withValues(alpha: 0.24);

  @override
  bool shouldRepaint(_BarPainter oldDelegate) => true;
}

/// The moodbar's color at [fraction] of the song, which lasts [total]
/// microseconds.
Color _moodAt(Analysis analysis, int total, double fraction) {
  final length = analysis.length.inMicroseconds;
  final at = length == 0 ? 0.0 : fraction * total / length;
  final i = (at * analysis.slices).floor().clamp(0, analysis.slices - 1);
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
    required int total,
    required double from,
    required double to,
    required double width,
  }) {
    final key = (analysis, total, from, to, width);
    if (last != null && last._key == key) return last;
    last?.dispose();
    final positions = <Offset>[];
    final colors = <Color>[];
    final mood = analysis.mood;
    final length = analysis.length.inMicroseconds;
    int sliceAt(double x) {
      final fraction = x / width * total / math.max(length, 1);
      return (fraction * analysis.slices).floor().clamp(0, analysis.slices - 1);
    }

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
      // Overlaps the next column, so no seam shows between them.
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
    required int total,
    required double from,
    required double to,
    required double left,
    required double right,
  }) {
    final key = (analysis, total, from, to, left, right);
    if (last != null && last._key == key) return last;
    final levels = analysis.levels;
    final length = analysis.length.inMicroseconds;
    final span = right - left;
    // The slice under a point of the bar.
    int sliceAt(double x) {
      final fraction = (x - left) / span * total / math.max(length, 1);
      return (fraction * analysis.slices).floor().clamp(0, analysis.slices - 1);
    }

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
      colors.add(_moodAt(analysis, total, (x + _width / 2 - left) / span));
    }
    return _Waveform._(key, rects, colors);
  }

  static const _step = 4.0, _width = 2.5;

  final Object _key;

  /// Each bar's left edge and level.
  final List<(double, double)> _rects;
  final List<Color> _colors;

  /// Bars [colored] by the moodbar, whatever is played, or else in [played]
  /// and [rest] on each side of [x], which cuts through the bar it is on.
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
        final height = math.max(2.5, level * tallest);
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
