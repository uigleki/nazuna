import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart' hide RepeatMode, Springs;

import '../data/settings.dart';
import '../library/analysis.dart';
import '../playback/player.dart';
import 'app_scope.dart';
import 'l10n.dart';
import 'motion.dart';
import 'sheet_layout.dart';
import 'theme.dart';
import 'tokens.dart';

/// The progress bar, which also seeks.
class SeekBar extends StatefulWidget {
  const SeekBar({super.key, required this.player, this.inlineTimes = false});

  final PlayerController player;

  /// Puts the times at the ends instead of below.
  final bool inlineTimes;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> with TickerProviderStateMixin {
  Timer? _timer;
  bool _seen = true;
  double _pixels = 0;
  late final _grip = SpringValue(this, spring: Springs.bouncy, tolerance: 0.01);
  final _frame = ValueNotifier(0);
  double? _scrub;
  Color _ink = const Color(0x00000000);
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
    _seen = TickerMode.valuesOf(context).enabled;
    _update();
  }

  void _update() {
    _follow();
    _frame.value++;
  }

  /// Moves with the song by one pixel of the screen at a time.
  /// A ticker would draw the whole window again on every frame, though nothing in it had moved.
  void _follow() {
    _timer?.cancel();
    _timer = null;
    if (!_player.playing || !_seen) return;
    final pixel = _pixels == 0
        ? _longestStep
        : _player.duration.inMicroseconds / _pixels;
    _timer = Timer.periodic(
      Duration(microseconds: pixel.clamp(8000, _longestStep).round()),
      (_) => _frame.value++,
    );
  }

  /// Keeps the times from changing late, in microseconds.
  static const _longestStep = 100000;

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
    _timer?.cancel();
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
    _ink = context.onPlayer;
    final bar = Semantics(
      slider: true,
      label: context.l10n.position,
      value: formatDuration(_player.duration * _progress),
      increasedValue: context.l10n.forward10,
      decreasedValue: context.l10n.back10,
      onIncrease: () => _nudge(10),
      onDecrease: () => _nudge(-10),
      child: LayoutBuilder(
        builder: (context, box) {
          final pixels = box.maxWidth * MediaQuery.devicePixelRatioOf(context);
          if (pixels != _pixels) {
            _pixels = pixels;
            _follow();
          }
          return MouseRegion(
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
                size: Size(
                  box.maxWidth,
                  widget.inlineTimes ? SheetLayout.denseTarget : Sizes.target,
                ),
                painter: _BarPainter(this),
              ),
            ),
          );
        },
      ),
    );
    if (widget.inlineTimes) {
      // As wide as the longest time, so the bar keeps still as they change.
      final longest = formatDuration(_player.duration)
          .replaceAll(RegExp('[0-9]'), '0');
      final painter = TextPainter(
        text: TextSpan(text: longest, style: _TimeText.style(context)),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return Row(
        spacing: Space.s,
        children: [
          SizedBox(
            width: width,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _time(false),
            ),
          ),
          Expanded(child: RepaintBoundary(child: bar)),
          SizedBox(width: width, child: _time(true)),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(child: bar),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [_time(false), _time(true)],
        ),
      ],
    );
  }
}

/// Rebuilds only when the text it shows changes.
class _TimeText extends StatefulWidget {
  const _TimeText({required this.frame, required this.text});

  static TextStyle style(BuildContext context) => _TimeTextState.style(context);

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

  static TextStyle style(BuildContext context) =>
      context.text.bodySmall!.copyWith(
        color: context.onPlayerDim,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: Text(_text, style: style(context)));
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
    final left = _Bar.gripped / 2;
    final right = size.width - _Bar.gripped / 2;
    double xOf(double fraction) => left + (right - left) * fraction;
    final x = xOf(state._progress);
    final from = xOf(span.start), to = xOf(span.end);
    final y = size.height / 2;
    final handle = math.min(_Bar.handleHeight, size.height);
    if (sound != null) _paintSilence(canvas, size, from, to);
    final style = analysis == null || total == 0
        ? SeekBarStyle.plain
        : settings.seekBarStyle;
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
        final columns = state._mood = _Moodbar.of(
          state._mood,
          analysis: analysis!,
          total: total,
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
        canvas.save();
        // The colors are what the bars show, so a slider's handle marks the position, standing out of all of them.
        if (colored) _clearForHandle(canvas, size, x, grip);
        waveform.paint(
          canvas,
          size,
          x: x,
          tallest: handle - _Bar.gap * 2,
          colored: colored,
          played: state._ink,
          rest: _faded(state._ink),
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
      ..color = _faded(state._ink);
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
        paint..color = _faded(state._ink),
      );
    }
    canvas.drawLine(
      Offset(from, y),
      Offset(x.clamp(from, to), y),
      paint..color = state._ink,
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
      Paint()..color = state._ink,
    );
  }

  /// What is still to play, in a faded [ink].
  Color _faded(Color ink) => ink.withValues(alpha: 0.24);

  @override
  bool shouldRepaint(_BarPainter oldDelegate) => true;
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

/// The moodbar's color at [fraction] of the song, which lasts [total] microseconds.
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
    // The slice under a point of the bar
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
