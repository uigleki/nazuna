import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'tokens.dart';

/// Moves a row of a reorderable list up and down, and leaves sideways swipes to the pages around it.
class DragHandle extends StatelessWidget {
  const DragHandle({super.key, required this.index, this.color});

  final int index;
  final Color? color;

  @override
  Widget build(BuildContext context) => _VerticalDragStartListener(
    index: index,
    child: MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: SizedBox.square(
        dimension: Sizes.target,
        child: Icon(
          Icons.drag_handle_rounded,
          color: color,
          semanticLabel: context.l10n.reorder,
        ),
      ),
    ),
  );
}

class _VerticalDragStartListener extends ReorderableDragStartListener {
  const _VerticalDragStartListener({
    required super.index,
    required super.child,
  });

  @override
  MultiDragGestureRecognizer createRecognizer() =>
      VerticalMultiDragGestureRecognizer(debugOwner: this);
}
