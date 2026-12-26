import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'frozen.dart';
import 'motion.dart';

/// Three bars that move while music plays.
class EqualizerBars extends StatefulWidget {
  const EqualizerBars({super.key, required this.playing});

  final bool playing;

  @override
  State<EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<EqualizerBars> {
  static const _round = Duration(milliseconds: 1400);

  static const _step = Duration(milliseconds: 66);

  final _beat = ValueNotifier(0.0);
  late final _ticker = SlowTicker(
    () => _beat.value =
        (_beat.value + _step.inMicroseconds / _round.inMicroseconds) % 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(EqualizerBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  void _update() {
    final run =
        widget.playing &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        !Still.of(context);
    _ticker.step = run ? _step : null;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _BarsPainter(_beat, widget.playing)),
  );
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.beat, this.playing) : super(repaint: beat);

  final ValueListenable<double> beat;
  final bool playing;

  static double _height(double t) => 5 + 13 * (1 - (2 * (t % 1) - 1).abs());

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final (i, speed) in const [2, 3, 2].indexed) {
      final h = playing ? _height(beat.value * speed + i * 0.31) : 5.0;
      final x = size.width / 2 + (i - 1) * 8;
      canvas.drawLine(
        Offset(x, size.height / 2 - h / 2),
        Offset(x, size.height / 2 + h / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter oldDelegate) =>
      playing != oldDelegate.playing;
}
