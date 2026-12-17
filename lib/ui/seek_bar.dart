import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode, Springs;

import '../playback/player.dart';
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
        paint..color = state._ink.withValues(alpha: 0.24),
      );
    }

    canvas.drawLine(Offset(left, y), Offset(x, y), paint..color = state._ink);
  }

  @override
  bool shouldRepaint(_BarPainter oldDelegate) => true;
}
