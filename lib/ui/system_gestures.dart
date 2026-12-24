import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Leaves drags that begin where the system takes gestures, such as going back or to another app, to the system.
///
/// Android lets the app follow such a drag until it recognizes a gesture of its own, and Flutter then ends the drag as if the finger had been lifted.
/// Whatever was dragged would go on to where it was headed.
class SystemGestures extends StatelessWidget {
  const SystemGestures({super.key, required this.child});

  final Widget child;

  static void _ignore(DragUpdateDetails _) {}

  @override
  Widget build(BuildContext context) {
    final edges = MediaQuery.systemGestureInsetsOf(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        // In front, so that of two drags recognized at once theirs wins
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: edges.left,
          child: const _Taken(),
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: edges.right,
          child: const _Taken(),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: edges.bottom,
          child: const _Taken(vertical: true),
        ),
      ],
    );
  }
}

/// Wins drags over what is behind it, and does nothing with them.
class _Taken extends StatelessWidget {
  const _Taken({this.vertical = false});

  /// Whether it takes drags up and down too, not only sideways.
  final bool vertical;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    excludeFromSemantics: true,
    supportedDevices: const {
      PointerDeviceKind.touch,
      PointerDeviceKind.stylus,
      PointerDeviceKind.invertedStylus,
    },
    onHorizontalDragUpdate: SystemGestures._ignore,
    onVerticalDragUpdate: vertical ? SystemGestures._ignore : null,
  );
}
