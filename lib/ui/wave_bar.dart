import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode, Springs;

import '../playback/player.dart';
import 'motion.dart';
import 'theme.dart';

/// The progress bar: a wave while playing, a straight line while paused.
class WaveBar extends StatefulWidget {
  const WaveBar({
    super.key,
    required this.player,
    this.amplitude = 3.2,
    this.stroke = 5,
    this.inlineTimes = false,
  });

  final PlayerController player;
  final double amplitude;
  final double stroke;

  /// Puts the times at the ends instead of below.
  final bool inlineTimes;

  @override
  State<WaveBar> createState() => _WaveBarState();
}

class _WaveBarState extends State<WaveBar> with TickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late final _wave = SpringValue(this, spring: Springs.gentle, tolerance: 0.01);
  late final _grip = SpringValue(this, spring: Springs.bouncy, tolerance: 0.01);
  final _frame = ValueNotifier(0);
  Duration _last = Duration.zero;
  double _phase = 0;
  double? _scrub;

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
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  void _update() {
    final moving = _player.playing && !reducedMotion(context);
    final height = moving && _scrub == null ? 1.0 : 0.0;
    if (_wave.target != height) _wave.to(height);
    if (_player.playing && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!_player.playing && _ticker.isActive) {
      _ticker.stop();
    }
    _frame.value++;
  }

  void _tick(Duration elapsed) {
    _phase += (elapsed - _last).inMicroseconds * 4e-6;
    _last = elapsed;
    _frame.value++;
  }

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
    _ticker.dispose();
    _wave.dispose();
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
    final bar = Semantics(
      slider: true,
      label: 'Position',
      value: formatDuration(_player.duration * _progress),
      increasedValue: 'Forward 10 seconds',
      decreasedValue: 'Back 10 seconds',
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
            onHorizontalDragCancel: _cancel,
            child: CustomPaint(
              size: Size(box.maxWidth, 28),
              painter: _WavePainter(this),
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
      style: const TextStyle(
        fontSize: 12,
        color: onPlayerDim,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ),
  );
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.state)
    : super(
        repaint: Listenable.merge([state._frame, state._wave, state._grip]),
      );

  final _WaveBarState state;

  @override
  void paint(Canvas canvas, Size size) {
    final grip = state._grip.value;
    final stroke = state.widget.stroke * (1 + 0.5 * grip);
    final y = size.height / 2;
    final left = stroke / 2;
    final right = size.width - stroke / 2;
    final x = left + (right - left) * state._progress;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = stroke;

    final rest = x + stroke * 1.8;
    if (rest < right) {
      canvas.drawLine(
        Offset(rest, y),
        Offset(right, y),
        paint..color = onPlayer.withValues(alpha: 0.24),
      );
    }

    final height = state.widget.amplitude * state._wave.value;
    final path = Path()..moveTo(left, y + _y(left, height));
    for (var at = left + 2; at < x; at += 2) {
      path.lineTo(at, y + _y(at, height));
    }
    path.lineTo(x, y + _y(x, height));
    canvas.drawPath(path, paint..color = onPlayer);
  }

  double _y(double x, double height) =>
      height.abs() < 0.01 ? 0 : height * math.sin(x * 0.19 - state._phase);

  @override
  bool shouldRepaint(_WavePainter oldDelegate) => true;
}
