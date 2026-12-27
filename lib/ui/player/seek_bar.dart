import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/settings.dart';
import '../../playback/player.dart';
import '../accent.dart';
import '../l10n.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'seek_bar_painter.dart';
import 'sheet_layout.dart';

/// The progress bar, which also seeks.
class SeekBar extends StatefulWidget {
  const SeekBar({super.key, this.inlineTimes = false});

  /// Puts the times at the ends instead of below.
  final bool inlineTimes;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> with TickerProviderStateMixin {
  late final _ticker = SlowTicker(() => _frame.value++);
  bool _seen = true;
  double _pixels = 0;
  late final _grip = SpringValue(
    this,
    spring: Springs.expressiveFastSpatial,
    tolerance: 0.01,
  );
  final _frame = ValueNotifier(0);
  double? _scrub;
  final _shapes = SeekBarShapes();
  late final Settings _settings = context.read<Settings>();

  late final _player = context.read<PlayerController>();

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
  void _follow() {
    final total = _player.duration.inMicroseconds;
    final pixel = _pixels == 0 || total == 0
        ? _longestStep
        : total / _pixels / _player.speed;
    _ticker.step = _player.playing && _seen
        ? Duration(microseconds: pixel.clamp(8000, _longestStep).round())
        : null;
  }

  /// Keeps the times from changing late, in microseconds.
  static const _longestStep = 100000;

  void _scrubTo(double x, double width) {
    // Without a length, there is no telling where to go
    if (_player.duration == Duration.zero) return;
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

  void _nudge(int seconds) => _player.seekBy(Duration(seconds: seconds));

  @override
  void dispose() {
    _player.removeListener(_update);
    _settings.removeListener(_update);
    _shapes.dispose();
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
    context.watch<PlayerController>();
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
              child: Accent.builder(
                builder: (context) => CustomPaint(
                  size: Size(
                    box.maxWidth,
                    widget.inlineTimes ? SheetLayout.denseTarget : Sizes.target,
                  ),
                  painter: SeekBarPainter(
                    player: _player,
                    style: () => _settings.seekBarStyle,
                    progress: () => _progress,
                    grip: _grip,
                    shapes: _shapes,
                    ink: context.onPlayer,
                    accent: Theme.of(context).colorScheme.primary,
                    repaint: _frame,
                  ),
                ),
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

  static TextStyle style(BuildContext context) =>
      context.text.bodySmall!.copyWith(
        color: context.onPlayerDim,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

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
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: Text(_text, style: _TimeText.style(context)));
}
