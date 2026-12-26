import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../artwork/colors.dart';
import 'tokens.dart';

/// A scrollbar that shows what the list has reached while its thumb is dragged.
class JumpBar extends RawScrollbar {
  const JumpBar({
    super.key,
    required ScrollController super.controller,
    required super.child,
    required this.bottom,
    required this.colors,
    this.letter,
    this.stopwatch = Stopwatch.new,
  }) : super(
         // Material's scrollbar
         interactive: true,
         thickness: Space.s,
         radius: const Radius.circular(Space.xs),
         minThumbLength: Sizes.target,
         fadeDuration: const Duration(milliseconds: 300),
         timeToFade: const Duration(milliseconds: 900),
       );

  /// Space covered by what floats above the list, which the list leaves empty at its end.
  final double bottom;

  /// The colors of the cover that plays, asked for as the thumb is grabbed: fading them would take the whole list along.
  final CoverColors Function() colors;

  /// What to show for the row a fraction of the way down the list, which is the one at the top of the view.
  /// Null for an unsorted list.
  final String Function(double fraction)? letter;

  final Stopwatch Function() stopwatch;

  @override
  RawScrollbarState<JumpBar> createState() => _JumpBarState();
}

class _JumpBarState extends RawScrollbarState<JumpBar> {
  static const _bubble = 56.0;

  /// Where the finger is, or null while the thumb is not held.
  final _finger = ValueNotifier<double?>(null);
  bool _hover = false;

  /// The offset at the last jump, and the time since then.
  double _jumpedTo = 0;
  late final _sinceJump = widget.stopwatch();

  @override
  void dispose() {
    _finger.dispose();
    super.dispose();
  }

  ColorScheme get _accent =>
      widget.colors().scheme(Theme.of(context).brightness);

  @override
  void updateScrollbarPainter() {
    final colors = Theme.of(context).colorScheme;
    scrollbarPainter
      ..color = _finger.value != null
          ? _accent.primary
          : colors.onSurface.withValues(alpha: _hover ? 0.5 : 0.3)
      ..textDirection = Directionality.of(context)
      ..thickness = widget.thickness!
      ..radius = widget.radius
      ..crossAxisMargin = 2
      ..minLength = widget.minThumbLength
      ..padding = EdgeInsets.only(bottom: widget.bottom)
      ..ignorePointer = !enableGestures;
  }

  @override
  void handleThumbPressStart(Offset localPosition) {
    super.handleThumbPressStart(localPosition);
    _hold(localPosition.dy);
  }

  @override
  void handleThumbPressUpdate(Offset localPosition) {
    super.handleThumbPressUpdate(localPosition);
    _hold(localPosition.dy);
  }

  @override
  void handleHover(PointerHoverEvent event) {
    super.handleHover(event);
    _setHover(isPointerOverThumb(event.position, event.kind));
  }

  @override
  void handleHoverExit(PointerExitEvent event) {
    super.handleHoverExit(event);
    _setHover(false);
  }

  void _setHover(bool hover) {
    if (hover == _hover) return;
    _hover = hover;
    updateScrollbarPainter();
  }

  bool _jumping() =>
      _finger.value != null &&
      _sinceJump.isRunning &&
      _sinceJump.elapsedMilliseconds < 120;

  void _hold(double? y) {
    final position = widget.controller!.position;
    final moved = (position.pixels - _jumpedTo).abs();
    if (_finger.value == null || moved > position.viewportDimension / 2) {
      _jumpedTo = position.pixels;
      _sinceJump.reset();
      _finger.value == null ? _sinceJump.stop() : _sinceJump.start();
    }
    _finger.value = y;
    updateScrollbarPainter();
  }

  // The base class reports no end when a drag is cancelled.
  void _release(PointerEvent _) {
    if (_finger.value != null) _hold(null);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerUp: _release,
    onPointerCancel: _release,
    child: LayoutBuilder(
      builder: (context, box) => Stack(
        fit: StackFit.expand,
        children: [
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              // The desktop adds its own on top of this one
              scrollbars: false,
              physics: _JumpPhysics(
                _jumping,
                parent: ScrollConfiguration.of(context)
                    .getScrollPhysics(context),
              ),
            ),
            child: super.build(context),
          ),
          ListenableBuilder(
            listenable: Listenable.merge([_finger, widget.controller]),
            builder: (context, _) {
              final y = _finger.value;
              final letter = widget.letter;
              if (y == null || letter == null) return const SizedBox();
              final position = widget.controller!.position;
              final length =
                  position.maxScrollExtent +
                  position.viewportDimension -
                  widget.bottom;
              final fraction = length > 0
                  ? (position.pixels / length).clamp(0.0, 1.0)
                  : 0.0;
              return Positioned(
                right: 56,
                top: (y - _bubble / 2).clamp(
                  0.0,
                  (box.maxHeight - widget.bottom - _bubble).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: IgnorePointer(
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: _bubble,
                      minHeight: _bubble,
                      maxHeight: _bubble,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: Space.l),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _accent.primaryContainer,
                      borderRadius: BorderRadius.circular(_bubble / 2),
                    ),
                    child: Text(
                      letter(fraction),
                      style: context.text.headlineSmall!.copyWith(
                        color: _accent.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    ),
  );
}

/// Holds back covers while the thumb races past them.
/// The framework only does so for flings, as a dragged list reports no velocity.
class _JumpPhysics extends ScrollPhysics {
  const _JumpPhysics(this.jumping, {super.parent});

  final bool Function() jumping;

  @override
  _JumpPhysics applyTo(ScrollPhysics? ancestor) =>
      _JumpPhysics(jumping, parent: buildParent(ancestor));

  @override
  bool recommendDeferredLoading(
    double velocity,
    ScrollMetrics metrics,
    BuildContext context,
  ) => jumping() || super.recommendDeferredLoading(velocity, metrics, context);
}
