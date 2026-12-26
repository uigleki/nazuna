import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'lyrics_line.dart';
import 'lyrics_motion.dart';

/// Keeps the times, and what the pointer touches, where the lines are drawn.
class LyricsDelegate extends FlowDelegate {
  LyricsDelegate(this.motion) : super(repaint: motion);

  final LyricsMotion motion;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth);

  @override
  void paintChildren(FlowPaintingContext context) {
    for (final (i, line) in motion.lines.indexed) {
      if (line.y > context.size.height || line.y + line.height < 0) continue;
      final y = (line.y + line.height / 2) / context.size.height;
      context.paintChild(
        i,
        transform: Matrix4.translationValues(0, line.y, 0),
        // Fades at the edges as the shader does
        opacity:
            motion.presence *
            motion.times *
            math.min(y / 0.12, (1 - y) / 0.18).clamp(0, 1),
      );
    }
  }

  @override
  bool shouldRepaint(LyricsDelegate oldDelegate) =>
      oldDelegate.motion != motion;
}

class LyricsPainter extends CustomPainter {
  LyricsPainter(this.motion, {required this.ink}) : super(repaint: motion);

  final LyricsMotion motion;

  /// The color of a line pointed at.
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = motion.shader;
    if (shader == null) return;
    final pixelRatio = motion.pixelRatio;
    for (final line in motion.lines) {
      if (line.empty) continue;
      if (line.y > size.height || line.y + line.height < 0) continue;
      final light = line.light.clamp(0.0, 1.0) * motion.presence;
      final middle = line.y + line.height / 2;
      if (line.hover > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              0,
              middle - line.height / 2 * line.scale,
              size.width,
              line.height * line.scale,
            ),
            Radius.circular(Corner.medium * line.scale),
          ),
          Paint()..color = ink.withValues(alpha: 0.12 * line.hover * light),
        );
      }

      final from = line.picture(line.from, pixelRatio);
      final to = line.mix > 0 ? line.picture(line.to, pixelRatio) : from;
      double snap(double at) => (at * pixelRatio).roundToDouble() / pixelRatio;
      final still = line.vy.abs() < 1 && line.mix == 1;
      var origin = Offset(
        (LinePadding.horizontal - LineMotion.bleed) * line.scale,
        middle -
            (line.height / 2 - LinePadding.vertical + LineMotion.bleed) *
                line.scale,
      );
      // Between pixels, resting text would be blurred by its own sampling.
      if (still) origin = Offset(snap(origin.dx), snap(origin.dy));
      Size sizeOf(ui.Image image, LineLook look) =>
          Size(image.width.toDouble(), image.height.toDouble()) *
          (line.scale / look.scale / pixelRatio);
      final fromSize = sizeOf(from, line.from);
      final toSize = sizeOf(to, line.mix > 0 ? line.to : line.from);
      shader
        ..setFloat(0, origin.dx)
        ..setFloat(1, origin.dy)
        ..setFloat(2, fromSize.width)
        ..setFloat(3, fromSize.height)
        ..setFloat(4, toSize.width)
        ..setFloat(5, toSize.height)
        ..setFloat(6, line.mix)
        ..setFloat(7, light)
        ..setFloat(8, size.height);
      _setSweep(shader, line, origin, light);
      shader
        ..setImageSampler(0, from, filterQuality: FilterQuality.low)
        ..setImageSampler(1, to, filterQuality: FilterQuality.low);
      _fillRect(canvas, origin & toSize, shader);
    }
  }

  void _setSweep(
    ui.FragmentShader shader,
    LineMotion line,
    Offset origin,
    double light,
  ) {
    final sweep = line.sweep;
    if (sweep == null) {
      shader.setFloat(9, light);
      return;
    }
    final row = sweep.at(motion.position, motion.softEdge);
    double x(double at) => origin.dx + (at + LineMotion.bleed) * line.scale;
    double y(double at) => origin.dy + (at + LineMotion.bleed) * line.scale;
    shader
      ..setFloat(9, math.min(light, motion.unsungLight * motion.presence))
      ..setFloat(10, x(row.from))
      ..setFloat(11, x(row.to))
      ..setFloat(12, row.top.isFinite ? y(row.top) : -1e6)
      ..setFloat(13, y(row.bottom))
      ..setFloat(14, y(sweep.bottom));
  }

  @override
  bool shouldRepaint(LyricsPainter oldDelegate) => true;
}

/// Impeller draws a rectangle with a shader through three offscreen passes, but vertices directly.
void _fillRect(Canvas canvas, Rect rect, ui.FragmentShader shader) {
  final corners = ui.Vertices(VertexMode.triangleStrip, [
    rect.topLeft,
    rect.topRight,
    rect.bottomLeft,
    rect.bottomRight,
  ]);
  canvas.drawVertices(corners, BlendMode.srcOver, Paint()..shader = shader);
  corners.dispose();
}
