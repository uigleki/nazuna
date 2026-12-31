import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../artwork/artwork.dart';
import '../motion.dart';
import '../tint.dart';

/// Two backgrounds in one, as the shader fades between no more than two.
class _Blend {
  ui.Image? _image;

  /// Replaces what was drawn before, which may itself be [from].
  ui.Image draw(ui.Image from, ui.Image to, double mix) {
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawImage(from, Offset.zero, Paint())
      ..drawImage(
        to,
        Offset.zero,
        Paint()..color = Colors.black.withValues(alpha: mix),
      );
    final picture = recorder.endRecording();
    final blended = picture.toImageSync(to.width, to.height);
    picture.dispose();
    _image?.dispose();
    return _image = blended;
  }

  void dispose() => _image?.dispose();
}

/// What is behind the player: the colors of the cover, which fade to those of the next and follow a swipe between the two.
class PlayerBackground extends ChangeNotifier {
  PlayerBackground(TickerProvider vsync, this._artwork)
    : _mix = AnimationController(
        vsync: vsync,
        value: 1,
        duration: Tint.duration,
      ) {
    _to = _artwork.current?.blurred.clone();
    _artwork.addListener(_onArtwork);
    _mix.addListener(notifyListeners);
    unawaited(_load());
  }

  static const _driftStep = Duration(milliseconds: 33);

  final ArtworkController _artwork;
  final AnimationController _mix;
  late final _drift = SlowTicker(() {
    _time += _driftStep.inMicroseconds / 1e6;
    notifyListeners();
  });

  // Starts away from zero, where the picture would be undistorted
  double _time = 20;
  _Backdrop? _backdrop;
  bool _disposed = false;

  // Clones, as the artwork of a song long gone may still fade out
  ui.Image? _from;
  ui.Image? _to;
  final _fading = _Blend();
  final _swiping = _Blend();
  final _leaving = _Blend();

  /// The background a swipe has just left, until its cover is out of view.
  /// The queue can't tell, as it may have been shuffled anew since.
  ({ui.Image image, double side})? _left;

  Future<void> _load() async {
    final backdrop = await _Backdrop.load();
    if (_disposed) return backdrop.dispose();
    _backdrop = backdrop;
    notifyListeners();
  }

  set drifts(bool value) => _drift.step = value ? _driftStep : null;

  void _onArtwork() {
    final next = _artwork.current?.blurred;
    final to = _to;
    if (next == null ? to == null : to != null && next.isCloneOf(to)) return;
    final from = _shown(_fading)?.clone();
    _from?.dispose();
    _from = from;
    to?.dispose();
    _to = next?.clone();
    _mix.forward(from: 0);
  }

  void _leave(({ui.Image image, double side})? left) {
    _left?.image.dispose();
    _left = left;
  }

  /// The background without a swipe, even halfway through a fade.
  ui.Image? _shown(_Blend blend) {
    final from = _from;
    final to = _to;
    return from == null || to == null || _mix.value == 1
        ? to
        : blend.draw(from, to, Tint.curve.transform(_mix.value));
  }

  /// Goes over to [next] at once, as a swipe to one [side] itself brought it.
  void swipedTo(ui.Image next, {required double side}) {
    final image = _shown(_leaving)?.clone();
    _leave(image == null ? null : (image: image, side: side));
    _to?.dispose();
    _to = next.clone();
    _mix.value = 1;
  }

  /// Fills [size], or is null while there is nothing to show.
  /// A [swipe], from -1 to 1, takes it to the [neighbor]'s as far as it takes the cover.
  ui.FragmentShader? shader(
    Size size, {
    required bool light,
    required double swipe,
    required ui.Image? Function() neighbor,
  }) {
    final backdrop = _backdrop;
    final to = _to;
    if (to == null || backdrop == null) return null;
    if (swipe.sign != _left?.side) _leave(null);
    final next = swipe == 0 ? null : _left?.image ?? neighbor();
    final (from, over, mix) = next == null
        ? (_from ?? to, to, Tint.curve.transform(_mix.value))
        : (_shown(_swiping)!, next, swipe.abs().clamp(0.0, 1.0));
    return backdrop.draw(
      size: size,
      time: _time,
      from: from,
      to: over,
      mix: mix,
      light: light,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _artwork.removeListener(_onArtwork);
    _mix.dispose();
    _drift.dispose();
    _backdrop?.dispose();
    _fading.dispose();
    _swiping.dispose();
    _leaving.dispose();
    _leave(null);
    _from?.dispose();
    _to?.dispose();
    super.dispose();
  }
}

/// The drifting colors behind the player.
/// They are so soft that a tiny picture holds all of them, and filling the window from it takes a fraction of the time.
class _Backdrop {
  _Backdrop._(this._colors, this._fill);

  static Future<_Backdrop> load() async {
    final [colors, fill] = await Future.wait([
      ui.FragmentProgram.fromAsset('shaders/backdrop.frag'),
      ui.FragmentProgram.fromAsset('shaders/backdrop_fill.frag'),
    ]);
    return _Backdrop._(colors.fragmentShader(), fill.fragmentShader());
  }

  static const _pixels = 160;

  final ui.FragmentShader _colors;
  final ui.FragmentShader _fill;
  ui.Image? _picture;

  ui.FragmentShader draw({
    required Size size,
    required double time,
    required ui.Image from,
    required ui.Image to,
    required double mix,
    required bool light,
  }) {
    const area = Rect.fromLTWH(0, 0, _pixels * 1.0, _pixels * 1.0);
    _colors
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, area.width)
      ..setFloat(3, area.height)
      ..setFloat(4, time)
      ..setFloat(5, mix)
      ..setFloat(6, light ? 1 : 0)
      ..setImageSampler(0, from, filterQuality: FilterQuality.medium)
      ..setImageSampler(1, to, filterQuality: FilterQuality.medium);
    final recorder = ui.PictureRecorder();
    Canvas(recorder, area).drawPaint(Paint()..shader = _colors);
    final recording = recorder.endRecording();
    _picture?.dispose();
    final picture = _picture = recording.toImageSync(_pixels, _pixels);
    recording.dispose();
    return _fill
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setImageSampler(0, picture, filterQuality: FilterQuality.low);
  }

  void dispose() {
    _picture?.dispose();
    _colors.dispose();
    _fill.dispose();
  }
}
