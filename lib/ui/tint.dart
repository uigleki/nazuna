import 'package:material_ui/material_ui.dart';

/// A color that fades to the next, in step with the player's background when a new cover brings it.
///
/// Only what stands out is worth this. Fading the whole theme instead rebuilds all that has a color, on every frame.
class Tint extends StatefulWidget {
  const Tint({
    super.key,
    required this.scheme,
    required this.color,
    required this.builder,
  });

  /// Tints the icons in [child].
  Tint.icons({
    super.key,
    required this.scheme,
    required this.color,
    required Widget child,
  }) : builder = ((_, color) => IconTheme.merge(
         data: IconThemeData(color: color),
         child: child,
       ));

  /// How the player takes on the colors of a new cover.
  static const duration = Duration(milliseconds: 700);
  static const curve = Curves.easeInOut;

  /// Where [color] is from, which tells a new cover from a button turned on or off.
  /// It has to be read outside of any button, as buttons fade the theme within them.
  final ColorScheme scheme;
  final Color color;
  final Widget Function(BuildContext context, Color color) builder;

  @override
  State<Tint> createState() => _TintState();
}

class _TintState extends State<Tint> with SingleTickerProviderStateMixin {
  /// Made for the first fade, as most rows of a list never have one.
  AnimationController? _fade;
  late Color _from = widget.color;

  double get _mix => Tint.curve.transform(_fade?.value ?? 1);

  Color get _color => Color.lerp(_from, widget.color, _mix)!;

  @override
  void didUpdateWidget(Tint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scheme.brightness != oldWidget.scheme.brightness) {
      // Between light and dark, icons and what is behind them would meet halfway
      _fade?.value = 1;
      return;
    }
    if (widget.color == oldWidget.color) return;
    _from = Color.lerp(_from, oldWidget.color, _mix)!;
    (_fade ??= AnimationController(vsync: this))
      ..duration = widget.scheme != oldWidget.scheme
          ? Tint.duration
          : Durations.short4
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _fade?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _fade ?? kAlwaysCompleteAnimation,
    builder: (context, _) => widget.builder(context, _color),
  );
}
