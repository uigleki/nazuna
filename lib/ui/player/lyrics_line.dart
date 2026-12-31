import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../library/lyrics.dart';
import '../tokens.dart';

/// How a line looks at rest.
/// Each look is a picture, drawn once: blurring and fading live text takes several offscreen buffers for every line and frame.
enum LineLook {
  active(1, 0),
  clear(rest, 0),
  soft1(rest, 1),
  soft2(rest, 1.5),
  soft3(rest, 2),
  soft4(rest, 2.5);

  const LineLook(this.scale, this.blur);

  final double scale;
  final double blur;

  static const rest = 0.94;

  static LineLook at(int distance) =>
      distance < 5 ? values[math.max(distance, 1)] : soft4;
}

/// A stretch of a line sung in one go: from [x] to [toX], within one row of the wrapped text.
typedef _Stretch = ({
  double start,
  double end,
  double x,
  double toX,
  double left,
  double right,
  double top,
  double bottom,
});

/// Where the words of a line are, to color them as they are sung.
class Sweep {
  Sweep(this._stretches, this.bottom);

  /// Null for a line whose words have no times.
  static Sweep? of(LyricLine line, TextPainter text) {
    if (line.marks.isEmpty) return null;
    final rows = text.computeLineMetrics();
    final bottoms = <double>[];
    for (final row in rows) {
      bottoms.add((bottoms.lastOrNull ?? 0) + row.height);
    }
    int rowOf(TextBox box) {
      final row = bottoms.indexWhere((b) => (box.top + box.bottom) / 2 < b);
      return row < 0 ? rows.length - 1 : row;
    }

    final found = <(double, double, int, TextBox)>[];
    for (final (i, to) in line.marks.indexed.skip(1)) {
      final from = line.marks[i - 1];
      final boxes = text.getBoxesForSelection(
        TextSelection(baseOffset: from.at, extentOffset: to.at),
      );
      final width = boxes.fold(0.0, (sum, box) => sum + box.right - box.left);
      if (width == 0) continue;
      var at = _msOf(from.time);
      final rate = (_msOf(to.time) - at) / width;
      for (final box in boxes) {
        final end = at + (box.right - box.left) * rate;
        found.add((at, end, rowOf(box), box));
        at = end;
      }
    }
    if (found.isEmpty) return null;
    return Sweep([
      for (final (start, end, row, box) in found)
        (
          start: start,
          end: end,
          x: box.start,
          toX: box.end,
          left: found.firstWhere((f) => f.$3 == row).$4.start,
          right: found.lastWhere((f) => f.$3 == row).$4.end,
          top: row == 0 ? double.negativeInfinity : bottoms[row - 1],
          bottom: bottoms[row],
        ),
    ], bottoms[found.last.$3]);
  }

  final List<_Stretch> _stretches;

  /// Where the translation starts, if there is one.
  final double bottom;

  static double _msOf(Duration time) =>
      time.inMicroseconds / Duration.microsecondsPerMillisecond;

  bool endsAfter(Duration position) => _stretches.last.end > _msOf(position);

  /// The row being sung at [position], sung up to `from` and not from `to` on, with [soft] between them.
  ({double top, double bottom, double from, double to}) at(
    Duration position,
    double soft,
  ) {
    final now = _msOf(position);
    var i = _stretches.length - 1;
    while (i > 0 && _stretches[i].start > now) {
      i--;
    }
    final s = _stretches[i];
    final length = s.end - s.start;
    final done = length > 0
        ? ((now - s.start) / length).clamp(0.0, 1.0)
        : (now < s.start ? 0.0 : 1.0);
    final edge = s.x + (s.toX - s.x) * done;
    // Starts before the row and ends after it, so its ends are not left half colored
    final width = s.right - s.left;
    final through = width == 0 ? 1.0 : (edge - s.left) / width;
    final reach = width < 0 ? -soft : soft;
    final to = edge + reach * through;
    return (top: s.top, bottom: s.bottom, from: to - reach, to: to);
  }
}

/// One line's motion and pictures.
/// Each has its own spring, so the lines follow one another instead of moving as a block.
/// Notifies once it is laid out, and is empty and has no height until then.
class LineMotion extends ChangeNotifier {
  /// Room for the blur to spread.
  static const bleed = 8.0;

  TextPainter? _text;
  Sweep? _sweep;
  final _pictures = <LineLook, ui.Image>{};

  double y = 0;
  double vy = 0;
  double scale = LineLook.rest;
  double vscale = 0;
  double light = 0;
  double hover = 0;
  bool hovered = false;

  LineLook from = LineLook.clear;
  LineLook to = LineLook.clear;
  double mix = 1;

  TextPainter? get text => _text;
  Sweep? get sweep => _sweep;
  bool get empty => _text?.plainText.isEmpty ?? true;
  double get height => switch (_text) {
    null => 0,
    final text => text.height + 2 * LinePadding.vertical,
  };

  /// Whether any of it is in a view as high as [view].
  /// Out of it, its pictures are let go of, and drawing it would make them again on every frame.
  bool isIn(double view) => y <= view && y + height >= 0;

  void layOut(TextPainter text, Sweep? sweep) {
    _text = text;
    _sweep = sweep;
    notifyListeners();
  }

  ui.Image picture(LineLook look, double pixelRatio) =>
      _pictures[look] ??= _draw(look, pixelRatio);

  bool has(LineLook look) => empty || _pictures.containsKey(look);

  ui.Image _draw(LineLook look, double pixelRatio) {
    final text = _text!;
    final scale = look.scale * pixelRatio;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    if (look.blur > 0) {
      canvas.saveLayer(
        null,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: look.blur,
            sigmaY: look.blur,
            tileMode: TileMode.decal,
          ),
      );
    }
    text.paint(canvas, const Offset(bleed, bleed));
    if (look.blur > 0) canvas.restore();
    final recording = recorder.endRecording();
    final image = recording.toImageSync(
      ((text.width + 2 * bleed) * scale).ceil(),
      ((text.height + 2 * bleed) * scale).ceil(),
    );
    recording.dispose();
    return image;
  }

  void forget() {
    for (final picture in _pictures.values) {
      picture.dispose();
    }
    _pictures.clear();
  }

  @override
  void dispose() {
    forget();
    _text?.dispose();
    super.dispose();
  }
}

abstract final class LinePadding {
  static const horizontal = Space.s;
  static const vertical = Space.s;

  /// Room on the right for the time of a line.
  static const time = Space.xxxl;
}
