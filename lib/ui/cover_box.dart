import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../artwork/covers.dart';
import '../library/song.dart';
import 'tokens.dart';

/// A cover in a list or grid.
class CoverBox extends StatelessWidget {
  const CoverBox(
    this.song, {
    super.key,
    required this.size,
    this.radius = Corner.small,
  });

  final Song? song;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final song = this.song;
    final colors = Theme.of(context).colorScheme;
    final (a, b) = song == null
        ? (colors.surfaceContainerHighest, colors.surfaceContainerHighest)
        : placeholderColors(song);
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [a, b],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.music_note_rounded,
          color: song == null ? colors.onSurfaceVariant : Colors.white70,
          size: size * 0.42,
        ),
      ),
    );
    Widget cover(Song song, {required bool shared, required Widget orElse}) =>
        Image(
          image: context.read<Covers>().sized(
            context,
            song,
            size,
            shared: shared,
          ),
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => orElse,
        );
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: size,
          height: size,
          color: colors.surfaceContainerHighest,
          // White covers would have no edge on a light page
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: colors.onSurface.withValues(alpha: 0.1)),
          ),
          child: song == null || !song.hasCover
              ? placeholder
              : cover(
                  song,
                  shared: true,
                  // It may have been read from another song, whose file is gone
                  orElse: cover(song, shared: false, orElse: placeholder),
                ),
        ),
      ),
    );
  }
}

/// An icon in the place of a cover.
class CoverIcon extends StatelessWidget {
  const CoverIcon(
    this.icon, {
    super.key,
    required this.size,
    this.radius = Corner.small,
  });

  final IconData icon;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        icon,
        size: size > Sizes.listImage ? Space.xxxl : null,
        color: colors.onPrimaryContainer,
      ),
    );
  }
}
