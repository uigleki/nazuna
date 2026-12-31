import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// A grid of [CoverTile]s, with more columns in a wider window.
class CoverGrid extends StatelessWidget {
  const CoverGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
  });

  final int itemCount;

  /// Builds an item with a cover of the size [side].
  final Widget Function(BuildContext context, int i, double side) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final text =
        Space.s +
        context.lineHeight(context.text.titleSmall!) +
        context.lineHeight(context.text.bodyMedium!) +
        Space.s;
    double? extent;
    late Widget grid;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        // The rest of the constraints change with every step of a scroll, which must not build every tile again
        if (constraints.crossAxisExtent == extent) return grid;
        extent = constraints.crossAxisExtent;
        final window = WindowClass.of(extent!);
        final gap = window.margin;
        final columns = window.index + 2;
        final width = extent! - gap * 2;
        final side = (width - gap * (columns - 1)) / columns;
        return grid = SliverPadding(
          padding: EdgeInsets.fromLTRB(gap, Space.s, gap, 0),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: gap,
              mainAxisSpacing: Space.s,
              mainAxisExtent: side + text,
            ),
            itemCount: itemCount,
            itemBuilder: (context, i) => itemBuilder(context, i, side),
          ),
        );
      },
    );
  }
}

/// A large cover over two lines of text, filling [color] when it stands out.
class CoverTile extends StatelessWidget {
  const CoverTile({
    super.key,
    required this.cover,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.locale,
    this.centered = false,
    this.color,
    this.inset = false,
    this.onHover,
    this.onFocusChange,
    this.trailing,
  });

  final Widget cover;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Locale? locale;
  final bool centered;
  final Color? color;

  /// Whether the text keeps clear of the edges of [color].
  final bool inset;
  final ValueChanged<bool>? onHover;
  final ValueChanged<bool>? onFocusChange;

  /// Beside the text.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    Widget line(String text, TextStyle style) => Padding(
      padding: EdgeInsets.symmetric(horizontal: inset ? Space.s : 0),
      child: Text(
        text,
        locale: locale,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
    final text = Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        line(title, context.text.titleSmall!),
        line(
          subtitle,
          context.text.bodyMedium!.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    return Material(
      color: color ?? Colors.transparent,
      borderRadius: BorderRadius.circular(Corner.medium),
      child: InkWell(
        onTap: onTap,
        onHover: onHover,
        onFocusChange: onFocusChange,
        borderRadius: BorderRadius.circular(Corner.medium),
        child: Column(
          crossAxisAlignment: centered
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            cover,
            const SizedBox(height: Space.s),
            if (trailing case final trailing?)
              Row(
                children: [
                  Expanded(child: text),
                  trailing,
                ],
              )
            else
              text,
          ],
        ),
      ),
    );
  }
}
