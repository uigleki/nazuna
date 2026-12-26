import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../artwork/artwork.dart';
import 'frozen.dart';
import 'tint.dart';

/// Gives the controls in [child] the colors of the cover that plays, and fades them to those of the next.
/// Text, icons and surfaces keep the neutral colors of the app.
///
/// All in [child] that reads the theme is built again on every frame of the fade, so it holds as little else as it can.
class Accent extends StatefulWidget {
  const Accent({super.key, required this.child});

  /// For a child that reads the colors itself, from the context it is given.
  Accent.builder({super.key, required WidgetBuilder builder})
    : child = Builder(builder: builder);

  final Widget child;

  @override
  State<Accent> createState() => _AccentState();
}

class _AccentState extends State<Accent> with SingleTickerProviderStateMixin {
  late final _artwork = context.read<ArtworkController>();
  late final _fade = AnimationController(
    vsync: this,
    duration: Tint.duration,
    value: 1,
  );
  late ColorScheme _fromLight = _to.light;
  late ColorScheme _fromDark = _to.dark;
  late var _to = _artwork.colors;

  double get _mix => Tint.curve.transform(_fade.value);

  @override
  void initState() {
    super.initState();
    _artwork.addListener(_recolor);
  }

  void _recolor() {
    if (identical(_to, _artwork.colors)) return;
    _fromLight = ColorScheme.lerp(_fromLight, _to.light, _mix);
    _fromDark = ColorScheme.lerp(_fromDark, _to.dark, _mix);
    _to = _artwork.colors;
    // Out of view, the fade would be wasted, or wait and show the old colors later
    motionSeen(context) ? _fade.forward(from: 0) : _fade.value = 1;
  }

  @override
  void dispose() {
    _artwork.removeListener(_recolor);
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    return AnimatedBuilder(
      animation: _fade,
      builder: (context, child) {
        final cover = ColorScheme.lerp(
          light ? _fromLight : _fromDark,
          _to.scheme(theme.brightness),
          _mix,
        );
        return Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(
              primary: cover.primary,
              onPrimary: cover.onPrimary,
              primaryContainer: cover.primaryContainer,
              onPrimaryContainer: cover.onPrimaryContainer,
              secondaryContainer: cover.secondaryContainer,
              onSecondaryContainer: cover.onSecondaryContainer,
            ),
          ),
          child: child!,
        );
      },
      // A theme brings its own color for icons, even over one set for the bar they are in
      child: IconTheme(data: IconTheme.of(context), child: widget.child),
    );
  }
}
