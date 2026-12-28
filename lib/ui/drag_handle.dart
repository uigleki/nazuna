import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'tokens.dart';

/// Moves a row of a reorderable list up and down, and leaves sideways swipes to the pages around it.
/// A tap does nothing, instead of what a tap on the row does.
class DragHandle extends StatefulWidget {
  const DragHandle({super.key, required this.index, this.color});

  final int index;
  final Color? color;

  @override
  State<DragHandle> createState() => _DragHandleState();
}

class _DragHandleState extends State<DragHandle> {
  var _pointer = PointerDeviceKind.touch;

  @override
  Widget build(BuildContext context) => _DragStartListener(
    index: widget.index,
    pointer: () => _pointer,
    child: Listener(
      // Called before the one around it, which then asks for the pointer
      onPointerDown: (event) => _pointer = event.kind,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () {},
          child: SizedBox.square(
            dimension: Sizes.target,
            child: Icon(
              Icons.drag_handle_rounded,
              color: widget.color,
              semanticLabel: context.l10n.reorder,
            ),
          ),
        ),
      ),
    ),
  );
}

class _DragStartListener extends ReorderableDragStartListener {
  const _DragStartListener({
    required super.index,
    required this.pointer,
    required super.child,
  });

  final ValueGetter<PointerDeviceKind> pointer;

  /// A mouse decides within a pixel or two, too few to tell a direction by.
  @override
  MultiDragGestureRecognizer createRecognizer() =>
      pointer() == PointerDeviceKind.mouse
      ? ImmediateMultiDragGestureRecognizer(debugOwner: this)
      : _LiftRecognizer(debugOwner: this);
}

/// Starts a drag once a finger moves up or down, or has rested long enough to mean it.
class _LiftRecognizer extends MultiDragGestureRecognizer {
  _LiftRecognizer({super.debugOwner});

  @override
  MultiDragPointerState createNewPointerState(PointerDownEvent event) =>
      _LiftState(event.position, event.kind, gestureSettings);

  @override
  String get debugDescription => 'lift';
}

class _LiftState extends MultiDragPointerState {
  _LiftState(super.initialPosition, super.kind, super.gestureSettings) {
    _timer = Timer(_rest, () => resolve(GestureDisposition.accepted));
  }

  /// Longer than most taps, and shorter than the long press of the row.
  static const _rest = Duration(milliseconds: 250);

  late final Timer _timer;

  @override
  void checkForResolutionAfterMove() {
    if (pendingDelta!.dy.abs() > computeHitSlop(kind, gestureSettings)) {
      resolve(GestureDisposition.accepted);
    }
  }

  @override
  void accepted(GestureMultiDragStartCallback starter) {
    _timer.cancel();
    starter(initialPosition);
  }

  @override
  void rejected() {
    _timer.cancel();
    super.rejected();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}
