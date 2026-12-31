import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';
import '../model/song.dart';
import '../playback/player.dart';
import '../playback/queue.dart';
import 'colors.dart';
import 'covers.dart';

/// Everything the player draws from one cover.
/// Its images last only as long as the [ArtworkController] has it, so whatever keeps one takes a clone.
class Artwork {
  const Artwork(
    this.small,
    this.blurred,
    this.colors, {
    this.cover,
    this.large,
  });

  /// The [Song.cover] this shows, or null for a placeholder.
  final String? cover;

  final ui.Image small;

  /// For the open player, only of the current song and those beside it.
  final ui.Image? large;

  ui.Image get image => large ?? small;

  /// Tiny and soft, to be stretched over the whole background.
  final ui.Image blurred;

  final CoverColors colors;

  Iterable<ui.Image> get _images => [small, ?large, blurred];

  Artwork withLarge(ui.Image? large) => identical(large, this.large)
      ? this
      : Artwork(small, blurred, colors, cover: cover, large: large);
}

/// Keeps the artwork of the current song and its neighbors ready.
class ArtworkController extends ChangeNotifier {
  ArtworkController(this._covers, this._player, this._settings)
    : _colors = switch (_settings.coverSeed) {
        final seed? => CoverColors.found(seed),
        null => CoverColors(themeSeed),
      } {
    _player.addListener(_update);
    _update();
  }

  static const _pixels = 1080;

  /// How many songs to either side are ready, as quick swipes pass one sooner than the next is read.
  static const _reach = 5;

  /// The current song and one to either side.
  static const _enlarged = 3;

  final Covers _covers;
  final PlayerController _player;
  final Settings _settings;
  final _ready = <SongVersion, Artwork>{};
  final _loading = <SongVersion>{};
  final _enlarging = <SongVersion>{};

  /// The images to dispose of once no artwork has them any more.
  /// The garbage collector sees nothing of their size, and would let them pile up.
  final _images = <ui.Image>{};

  /// Whether all artwork that is wanted is there, so that no more covers are asked for.
  @visibleForTesting
  bool get idle => _loading.isEmpty && _enlarging.isEmpty;

  /// The nearest first.
  var _wanted = <SongVersion, Song>{};

  Artwork? _current;

  /// The artwork of the current song, or of the last one until it is ready.
  Artwork? get current => _current;

  CoverColors _colors;

  /// The colors of [current], or until there is one, those the app last had.
  CoverColors get colors => _colors;

  Artwork? of(Song? song) => song == null ? null : _ready[song.version];

  void _update() {
    _wanted = {
      for (final QueueEntry(:song) in _player.queue.near(_reach))
        song.version: song,
    };
    for (final (i, song) in _wanted.values.indexed) {
      final key = song.version;
      final same = _sameCover(song);
      final artwork = _ready[key] ?? same;
      if (artwork != null) {
        _ready[key] = artwork.withLarge(
          i < _enlarged ? artwork.large ?? same?.large : null,
        );
      } else if ((i == 0 || _loading.isEmpty) && _loading.add(key)) {
        unawaited(_load(song));
      }
    }
    _ready.removeWhere((key, _) => !_wanted.containsKey(key));
    unawaited(_enlarge());
    _settle();
    _release();
  }

  /// Takes over the images of [artwork], which others may share.
  void _keep(SongVersion key, Artwork artwork) {
    _ready[key] = artwork;
    _images.addAll(artwork._images);
  }

  void _release() {
    final used = {
      for (final artwork in [..._ready.values, ?_current]) ...artwork._images,
    };
    _images.removeWhere((image) {
      if (used.contains(image)) return false;
      image.dispose();
      return true;
    });
  }

  /// What another song of the album has, with its large cover if it could be read.
  Artwork? _sameCover(Song song) {
    if (!song.hasCover) return null;
    final same = _ready.values.where((a) => a.cover == song.cover);
    return same
            .where((a) => a.large != null && a.large != a.small)
            .firstOrNull ??
        same.firstOrNull?.withLarge(null);
  }

  void _settle() {
    final song = _player.song;
    final next = of(song) ?? (song == null ? null : _current);
    if (identical(next, _current)) return;
    _current = next;
    if (next != null) {
      _colors = next.colors;
      _settings.coverSeed = next.colors.seed.toARGB32();
    }
    notifyListeners();
  }

  Future<void> _load(Song song) async {
    final key = song.version;
    final (a, b) = placeholderColors(song);
    ui.Image? small;
    CoverColors? colors;
    if (song.hasCover) {
      try {
        small = await _covers.small(song);
        var known = await _covers.knownSeed(song.cover!);
        if (known == null) {
          if (_current == null &&
              _settings.coverSeed != null &&
              key == _wanted.keys.firstOrNull) {
            // With the colors of last time, as there is nothing else to show yet
            final blurred = await _blur(small);
            _keep(key, Artwork(small.clone(), blurred, _colors));
            _settle();
          }
          if (!_wanted.containsKey(key)) {
            // Gives way to the covers the queue is near now
            small.dispose();
            _loading.remove(key);
            return _update();
          }
          known = await _covers.findSeed(song.cover!, small);
        }
        colors = CoverColors.found(known);
      } on Object {
        // Shown as a song without a cover
      }
    }
    final cover = small == null ? null : song.cover;
    small ??= await _placeholder(a, b);
    final blurred = _ready[key]?.blurred ?? await _blur(small);
    _keep(
      key,
      Artwork(
        small,
        blurred,
        colors ?? CoverColors(a),
        cover: cover,
        large: _ready[key]?.large,
      ),
    );
    _loading.remove(key);
    _update();
    notifyListeners();
  }

  /// Reads the nearest large cover that is missing, one at a time, as each takes a while.
  /// That of the current song may join one other, but no more, or quick skips would pile up.
  Future<void> _enlarge() async {
    for (final (i, song) in _wanted.values.take(_enlarged).indexed) {
      final artwork = _ready[song.version];
      if (!song.hasCover || artwork == null || artwork.large != null) continue;
      if (_enlarging.length > (i == 0 ? 1 : 0)) return;
      if (!_enlarging.add(song.version)) continue;
      ui.Image? large;
      try {
        large = await _covers.load(song, _pixels);
      } on Object {
        // The small one stays
      }
      _enlarging.remove(song.version);
      if (_ready[song.version] case final artwork?) {
        _keep(
          song.version,
          artwork.withLarge(large ?? artwork.large ?? artwork.small),
        );
      } else {
        large?.dispose();
      }
      _update();
      return notifyListeners();
    }
  }

  static Future<ui.Image> _draw(int size, void Function(Canvas) paint) {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder));
    final picture = recorder.endRecording();
    return picture.toImage(size, size).whenComplete(picture.dispose);
  }

  static Future<ui.Image> _placeholder(Color a, Color b) => _draw(640, (
    canvas,
  ) {
    final middle = Color.lerp(a, b, 0.5)!;
    // Impeller on OpenGL misplaces gradient shaders in offscreen pictures
    canvas.drawVertices(
      ui.Vertices(
        VertexMode.triangleStrip,
        const [Offset.zero, Offset(640, 0), Offset(0, 640), Offset(640, 640)],
        colors: [a, middle, middle, b],
      ),
      BlendMode.dst,
      Paint(),
    );
    const icon = Icons.music_note_rounded;
    final glyph = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 250,
          color: Colors.white70,
        ),
      ),
    )..layout();
    glyph.paint(canvas, Offset(320 - glyph.width / 2, 320 - glyph.height / 2));
    glyph.dispose();
  });

  static Future<ui.Image> _blur(ui.Image image) => _draw(64, (canvas) {
    const rect = Rect.fromLTWH(0, 0, 64, 64);
    canvas.saveLayer(
      rect,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 5,
          sigmaY: 5,
          tileMode: TileMode.mirror,
        ),
    );
    paintCover(canvas, rect, image);
    canvas.restore();
  });

  static void paintCover(Canvas canvas, Rect rect, ui.Image image) {
    final size = Size(image.width.toDouble(), image.height.toDouble());
    final side = size.shortestSide;
    canvas.drawImageRect(
      image,
      Rect.fromCenter(
        center: size.center(Offset.zero),
        width: side,
        height: side,
      ),
      rect,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  void dispose() {
    _player.removeListener(_update);
    for (final image in _images) {
      image.dispose();
    }
    super.dispose();
  }
}
