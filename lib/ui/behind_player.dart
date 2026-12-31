import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'frozen.dart';
import 'player/sheet_controller.dart';
import 'player/sheet_layout.dart';

/// The library, stepping back as the player comes up over it.
class BehindPlayer extends StatelessWidget {
  const BehindPlayer({super.key, required this.sheet, required this.child});

  final SheetController sheet;
  final Widget child;

  /// How far the player opens before the library steps back.
  /// Too little to see, but its spring takes long to close the rest.
  static const _rest = 0.03;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: sheet.open,
      child: RepaintBoundary(child: child),
      builder: (context, child) {
        final open = sheet.open.value;
        final p = open < _rest ? 0.0 : math.min(open, 1.0);
        final covered = p >= 1;
        final scale = sheet.calm ? 1.0 : 1 - 0.05 * p;
        final layout = SheetLayout.of(context, open: p, page: 0);
        final center = Offset(layout.size.width / 2, layout.size.height * 0.4);
        // Where the sheet is in this scaled page, within its round corners.
        Offset inside(Offset at) => center + (at - center) / scale;
        final hidden = Rect.fromPoints(
          inside(layout.sheet.topLeft.translate(1, 32)),
          inside(layout.sheet.bottomRight.translate(-1, -layout.radius)),
        );
        return Visibility.maintain(
          visible: !covered,
          child: Inert(
            inert: sheet.isOpen,
            child: Transform(
              transform: Matrix4.diagonal3Values(scale, scale, 1),
              origin: center,
              child: Frozen(
                frozen: p > 0 && !covered,
                opacity: 1 - 0.55 * p,
                hidden: p > 0 && !sheet.calm ? hidden : null,
                child: Still(still: p > 0, child: child!),
              ),
            ),
          ),
        );
      },
    );
  }
}
