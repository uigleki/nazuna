import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A Material 3 list item with two lines: a 56 dp image, the text, and what follows it, filling [color] in a rounded shape inset from the edges when it stands out.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.leading,
    required this.child,
    required this.onTap,
    this.trailing = const [],
    this.color,
    this.onHover,
    this.onFocusChange,
  });

  /// A list item's height, or what its two lines need where the text is larger.
  static double heightOf(BuildContext context) => math.max(
    Sizes.listItem,
    context.lineHeight(context.text.bodyLarge!) +
        context.lineHeight(context.text.bodyMedium!) +
        Space.s,
  );

  final Widget leading;
  final Widget child;
  final VoidCallback onTap;
  final List<Widget> trailing;
  final Color? color;
  final ValueChanged<bool>? onHover;
  final ValueChanged<bool>? onFocusChange;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: heightOf(context),
    // The leading image starts at the window margin
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: WindowClass.at(context).margin - Space.s,
      ),
      child: Material(
        color: color ?? Colors.transparent,
        borderRadius: BorderRadius.circular(Corner.large),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onHover: onHover,
          onFocusChange: onFocusChange,
          // The inset and these make Material's 16 dp before the image, and 24 dp after the last icon, whose button pads it by 12.
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.s,
              end: Space.xs,
            ),
            child: Row(
              children: [
                leading,
                const SizedBox(width: Space.l),
                Expanded(flex: 5, child: child),
                if (trailing.isNotEmpty) const SizedBox(width: Space.l),
                ...trailing,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
