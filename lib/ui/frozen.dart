import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shows [child] at [opacity], as a still picture while [frozen].
///
/// Fading or scaling live content needs a fresh offscreen buffer and fresh glyphs on every frame, which takes longer than a frame has.
class Frozen extends StatefulWidget {
  const Frozen({
    super.key,
    required this.frozen,
    this.opacity = 1,
    this.hidden,
    required this.child,
  });

  final bool frozen;
  final double opacity;

  /// What something opaque covers.
  /// Leaving it out saves filling those pixels twice.
  final Rect? hidden;
  final Widget child;

  @override
  State<Frozen> createState() => _FrozenState();
}

class _FrozenState extends State<Frozen> {
  late final _controller = SnapshotController(allowSnapshotting: widget.frozen);
  late final _painter = _FadePainter(widget.opacity);

  @override
  void didUpdateWidget(Frozen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.allowSnapshotting = widget.frozen;
    _painter
      ..opacity = widget.opacity
      ..hidden = widget.hidden;
  }

  @override
  void dispose() {
    _controller.dispose();
    _painter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _controller,
    painter: _painter,
    mode: SnapshotMode.permissive,
    child: widget.child,
  );
}

class _FadePainter extends SnapshotPainter {
  _FadePainter(this._opacity);

  double _opacity;
  set opacity(double value) {
    if (value == _opacity) return;
    _opacity = value;
    notifyListeners();
  }

  Rect? _hidden;
  set hidden(Rect? value) {
    if (value == _hidden) return;
    _hidden = value;
    notifyListeners();
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) {
    if (_opacity > 0) painter(context, offset);
  }

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    if (_opacity <= 0) return;
    final paint = Paint()
      ..color = Color.fromRGBO(0, 0, 0, _opacity)
      ..filterQuality = FilterQuality.low;
    void draw(Rect part) {
      if (part.isEmpty) return;
      context.canvas.drawImageRect(
        image,
        Rect.fromLTRB(
          part.left * pixelRatio,
          part.top * pixelRatio,
          part.right * pixelRatio,
          part.bottom * pixelRatio,
        ),
        part.shift(offset),
        paint,
      );
    }

    final all = Offset.zero & size;
    final hidden = _hidden?.intersect(all);
    if (hidden == null || hidden.isEmpty) return draw(all);
    draw(Rect.fromLTRB(0, 0, size.width, hidden.top));
    draw(Rect.fromLTRB(0, hidden.top, hidden.left, size.height));
    draw(Rect.fromLTRB(hidden.right, hidden.top, size.width, size.height));
    draw(Rect.fromLTRB(hidden.left, hidden.bottom, hidden.right, size.height));
  }

  @override
  bool shouldRepaint(_FadePainter oldPainter) => true;
}

/// Whether motion that begins now in [context] would be seen.
/// Tells only once, without building [context] again when that changes.
bool motionSeen(BuildContext context) =>
    TickerMode.getValuesNotifier(context).value.enabled &&
    !(context.getInheritedWidgetOfExactType<Still>()?.still ?? false);

/// Whether what is below is a still picture or covered, for motion without an end, which then waits.
/// A [TickerMode] would also hold up the pages that open meanwhile.
class Still extends InheritedWidget {
  const Still({super.key, required this.still, required super.child});

  final bool still;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Still>()?.still ?? false;

  @override
  bool updateShouldNotify(Still oldWidget) => still != oldWidget.still;
}

/// Keeps touches, the focus, and screen readers out of [child] while [inert].
class Inert extends StatelessWidget {
  const Inert({super.key, required this.inert, required this.child});

  final bool inert;
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    excluding: inert,
    child: ExcludeSemantics(
      excluding: inert,
      child: IgnorePointer(ignoring: inert, child: child),
    ),
  );
}
