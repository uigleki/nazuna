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

  /// The space between the window's edges and its content.
  double get margin => this == compact ? Space.l : Space.xl;
}

/// Material 3's height below which a window is compact in height, as a
/// phone held sideways is.
const compactHeight = 480.0;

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
  static const extraSmall = 4.0;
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

  /// The image leading a list item, and the height of a list item with two
  /// lines.
  static const listImage = 56.0;
  static const listItem = 72.0;

  /// A floating action button.
  static const fab = 56.0;

  /// The height of a small top app bar, and of a toolbar along an edge.
  static const bar = 64.0;
}

extension TextRoles on BuildContext {
  TextTheme get text => Theme.of(this).textTheme;
}

/// Material 3 Expressive's icon buttons by size, from material_ui's
/// generated tokens: the side, the icon, and the corners a round toggle
/// takes while on.
class ExpressiveButton {
  const ExpressiveButton._(this.side, this.icon, this.square);

  factory ExpressiveButton.of(ButtonSizeVariant size) => switch (size) {
    ButtonSizeVariant.xSmall => const ExpressiveButton._(32, 20, 12),
    ButtonSizeVariant.small => const ExpressiveButton._(40, 24, 12),
    ButtonSizeVariant.medium => const ExpressiveButton._(56, 24, 16),
    ButtonSizeVariant.large => const ExpressiveButton._(96, 32, 28),
    ButtonSizeVariant.xLarge => const ExpressiveButton._(136, 40, 28),
  };

  final double side;
  final double icon;
  final double square;
}
