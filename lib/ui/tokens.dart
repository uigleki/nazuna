import 'package:material_ui/material_ui.dart';

/// Material 3's window size classes, by width.
enum WindowClass {
  compact,
  medium,
  expanded,
  large,
  extraLarge;

  static WindowClass of(double width) => switch (width) {
    < 600 => compact,
    < 840 => medium,
    < 1200 => expanded,
    < 1600 => large,
    _ => extraLarge,
  };

  static WindowClass at(BuildContext context) =>
      of(MediaQuery.sizeOf(context).width);

  /// The space between the window's edges and its content.
  double get margin => this == compact ? Space.l : Space.xl;
}

/// Material 3's height below which a window is compact in height, as a phone held sideways is.
const compactHeight = 480.0;

/// Whether a window has the room of a desktop's.
bool isDesktop(BuildContext context) =>
    isDesktopSize(MediaQuery.sizeOf(context));

bool isDesktopSize(Size size) =>
    size.height >= compactHeight &&
    WindowClass.of(size.width).index >= WindowClass.expanded.index;

/// Material 3's spacing, on its 4 dp grid.
abstract final class Space {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 48.0;
}

/// Material 3's shape scale.
abstract final class Corner {
  static const small = 8.0;
  static const medium = 12.0;
  static const large = 16.0;
  static const extraLarge = 28.0;
}

/// Material 3's sizes of the parts of things.
abstract final class Sizes {
  /// The least size of anything that takes a touch.
  static const target = kMinInteractiveDimension;
  static const icon = 24.0;

  /// The image leading a list item, and the height of a list item with two lines.
  static const listImage = 56.0;
  static const listItem = 72.0;

  /// The height of a small top app bar, and of a toolbar along an edge.
  static const bar = 64.0;
}

extension TextRoles on BuildContext {
  TextTheme get text => Theme.of(this).textTheme;

  /// The height of a line of [style] at the system's text size.
  double lineHeight(TextStyle style) =>
      (MediaQuery.textScalerOf(this).scale(style.fontSize!) *
              (style.height ?? 1))
          .ceilToDouble();
}
