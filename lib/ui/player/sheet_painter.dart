import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode;

import '../../artwork/artwork.dart';
import '../../artwork/covers.dart';
import '../../library/song.dart';
import '../../playback/queue.dart';
import '../tokens.dart';
import 'background.dart';
import 'sheet_layout.dart';

/// Draws the background and the covers, which change on every frame, without building or laying out widgets.
class SheetPainter extends CustomPainter {
  SheetPainter({
    required this.layout,
    required this.background,
    required this.artwork,
    required this.queue,
    required this.colors,
    required this.swipe,
    required this.pulse,
    required this.calm,
  }) : super(repaint: Listenable.merge([background, artwork, swipe, pulse]));

  final SheetLayout layout;
  final PlayerBackground background;
  final ArtworkController artwork;
  final PlayQueue queue;
  final ColorScheme colors;

  /// How far the cover is off its place, in pixels.
  final ValueListenable<double> swipe;

  /// The size of the cover.
  final ValueListenable<double> pulse;

  /// Whether the background stays out of a swipe.
  final bool calm;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(layout.radius));
    if (layout.open < 1) {
      // Material 3's level 3, as other floating bars are
      canvas.drawShadow(Path()..addRRect(shape), colors.shadow, 6, false);
    }
    _paintBackdrop(canvas, shape);
    if (swipe.value == 0) {
      _paintCovers(canvas);
    } else {
      canvas
        ..save()
        ..clipRRect(shape);
      _paintCovers(canvas);
      canvas.restore();
    }
  }

  void _paintBackdrop(Canvas canvas, RRect shape) {
    final swipe = calm ? 0.0 : this.swipe.value;
    final shader = background.shader(
      shape.outerRect.size,
      light: colors.brightness == Brightness.light,
      swipe: swipe / layout.sheet.width,
      neighbor: () => artwork
          .of((swipe > 0 ? queue.preceding : queue.following)?.song)
          ?.blurred,
    );
    final paint = shader == null
        ? (Paint()..color = colors.surfaceContainerHighest)
        : (Paint()..shader = shader);
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawPaint(paint)
      ..restore();
  }

  void _paintCovers(Canvas canvas) {
    final swipe = this.swipe.value;
    final open = layout.open.clamp(0.0, 1.0);
    final pulse = 1 + (this.pulse.value - 1) * open * (1 - layout.away);

    void draw(Song? song, Artwork? art, Rect slot, double scale, double round) {
      if (art == null && song == null || slot.width < 1) return;
      final box = Rect.fromCenter(
        center: slot.center,
        width: slot.width * scale,
        height: slot.height * scale,
      );
      final radius = Radius.circular(round * scale);
      final shape = RRect.fromRectAndRadius(box, radius);
      if (open > 0.1) {
        canvas.drawRRect(
          shape.shift(Offset(0, 10 * open)),
          Paint()
            ..color = Colors.black.withValues(alpha: 0.32 * open)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 20 * open),
        );
      }
      canvas
        ..save()
        ..clipRRect(shape);
      if (art != null) {
        ArtworkController.paintCover(canvas, box, art.image);
      } else {
        final (a, b) = placeholderColors(song!);
        canvas.drawRect(
          box,
          Paint()
            ..shader = ui.Gradient.linear(box.topLeft, box.bottomRight, [a, b]),
        );
      }
      canvas.restore();
    }

    final pitch = layout.sheet.width;
    final slot = layout.cover;
    final round = layout.coverRadius();
    if (swipe > 0.5) {
      final song = queue.preceding?.song;
      draw(song, artwork.of(song), slot.translate(swipe - pitch, 0), 1, round);
    } else if (swipe < -0.5) {
      final song = queue.following?.song;
      draw(song, artwork.of(song), slot.translate(swipe + pitch, 0), 1, round);
    }
    final song = queue.current?.song;
    final art = artwork.of(song) ?? artwork.current;
    draw(song, art, slot.translate(swipe, 0), pulse, round);
    final second = layout.secondCover;
    if (second == null || layout.compactOpacity == 0) return;
    canvas.saveLayer(
      // With room for its shadow
      second.inflate(Space.xxxl * 2),
      Paint()..color = Colors.black.withValues(alpha: layout.compactOpacity),
    );
    draw(song, art, second, 1, layout.coverRadius(small: true));
    canvas.restore();
  }

  @override
  bool shouldRepaint(SheetPainter oldDelegate) => true;
}

/// Keeps a page from showing behind the seek bar, which is still on its way down while the page comes in.
class AboveSeek extends CustomClipper<Rect> {
  AboveSeek(this.layout);

  final SheetLayout layout;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, layout.seek.top - layout.panel(0).top);

  @override
  bool shouldReclip(AboveSeek oldClipper) => true;
}
