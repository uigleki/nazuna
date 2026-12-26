import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_color_utilities/material_color_utilities.dart'
    show QuantizerCelebi, Score;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../data/cache.dart';
import '../data/database.dart';
import '../data/settings.dart';
import '../library/song.dart';
import '../library/tags.dart';
import '../playback/player.dart';
import '../playback/queue.dart';
import 'app_scope.dart';
import 'theme.dart';
import 'tokens.dart';

/// Reads covers out of music files, keeping small ones on disk.
class Covers {
  Covers(this._database, String cache) : _thumbs = p.join(cache, 'thumbs');

  final Database _database;
  final String _thumbs;

  /// Physical pixels of the covers in lists.
  static const thumbSize = 168;

  /// Deletes the covers other than [ids], and keeps the cache from growing without end.
  Future<void> trim(Set<String> ids) => trimCache(
    _thumbs,
    names: ids,
    extension: '.png',
    limit: 200 * 1000 * 1000,
  );

  /// Bounds how many large covers are in memory at once.
  final _slots = _Semaphore(3);

  static Future<Uint8List?> read(Song song) {
    final path = song.path;
    final cover = song.cover;
    if (cover == null) return Future.value();
    return Isolate.run(() {
      try {
        return readPicture(path, cover);
      } on FileSystemException {
        return null;
      } on RangeError {
        return null;
      }
    });
  }

  /// The cover for a square of [side], and no smaller than those kept on disk.
  /// Unless it is [shared], it comes from the file of [song] itself, and from no other of the album.
  ImageProvider sized(
    BuildContext context,
    Song song,
    double side, {
    bool shared = true,
  }) => _CoverImage(song, _pixels(context, side), this, shared: shared);

  /// In steps, as each size is read from the file anew while a window is resized.
  static int _pixels(BuildContext context, double side) {
    const step = 128;
    final pixels = side * MediaQuery.devicePixelRatioOf(context);
    return pixels.round() <= thumbSize
        ? thumbSize
        : (pixels / step).ceil() * step;
  }

  /// The cover as lists show it, from the memory they share.
  Future<ui.Image> _small(Song song) async {
    try {
      return await _shared(_CoverImage(song, thumbSize, this));
    } on Object {
      // Perhaps read from another song of the album, whose file is gone
      return _load(song, thumbSize);
    }
  }

  static Future<ui.Image> _shared(_CoverImage cover) {
    final done = Completer<ui.Image>();
    final stream = cover.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (info, _) => done.complete(info.image),
      onError: done.completeError,
    );
    stream.addListener(listener);
    return done.future.whenComplete(() => stream.removeListener(listener));
  }

  /// What the covers around those on screen may take, in bytes.
  static const _around = 40 * 1000 * 1000;

  Iterator<_CoverImage> _next = const <_CoverImage>[].iterator;
  bool _reading = false;

  /// Songs not to read ahead again, as their files hold no cover or are gone.
  final _failed = <SongVersion>{};

  /// Reads the covers around [items] at [index], the nearest first, before they are scrolled to.
  /// Flutter leaves out those that pass too fast, unless they are in memory.
  void readAround<T>(
    BuildContext context,
    List<T> items,
    int index,
    Song? Function(T) songOf, {
    double side = Sizes.listImage,
  }) {
    final size = _pixels(context, side);
    final reach = _around ~/ (size * size * 4) ~/ 2;
    Iterable<_CoverImage> covers() sync* {
      for (var by = 0; by <= reach; by++) {
        for (final at in {index + by, index - by}) {
          if (at < 0 || at >= items.length) continue;
          final song = songOf(items[at]);
          if (song == null || !song.hasCover) continue;
          yield _CoverImage(song, size, this, ahead: true);
        }
      }
    }

    _next = covers().iterator;
    if (!_reading) unawaited(_readNext());
  }

  Future<void> _readNext() async {
    _reading = true;
    // Those on screen ask first
    await null;
    while (_next.moveNext()) {
      final cover = _next.current;
      if (_failed.contains(cover.song.version)) continue;
      if (PaintingBinding.instance.imageCache.containsKey(cover)) continue;
      try {
        (await _shared(cover)).dispose();
      } on Object {
        _failed.add(cover.song.version);
      }
    }
    _reading = false;
  }

  /// By [Song.cover].
  late final Future<Map<String, int>> _seeds = _database.seeds;

  /// The color of [image], the cover with the ID [cover], which takes long to find.
  Future<int> _findSeed(String cover, ui.Image image) async {
    final seed = await compute(seedOf, (await image.toByteData())!);
    (await _seeds)[cover] = seed;
    unawaited(_database.write(() => _database.keepSeed(cover, seed)));
    return seed;
  }

  Iterator<Song> _unseeded = const <Song>[].iterator;
  bool _seeding = false;

  /// Finds the colors of the covers of [songs] that have none yet, one at a time, so that the player need not wait for them.
  Future<void> findSeeds(List<Song> songs) async {
    _unseeded = songs.iterator;
    if (_seeding) return;
    _seeding = true;
    final seeds = await _seeds;
    while (_unseeded.moveNext()) {
      final song = _unseeded.current;
      final cover = song.cover;
      if (cover == null || seeds.containsKey(cover)) continue;
      if (_failed.contains(song.version)) continue;
      try {
        final image = await _load(song, thumbSize, ahead: true);
        await _findSeed(cover, image);
        image.dispose();
      } on Object {
        _failed.add(song.version);
      }
    }
    _seeding = false;
  }

  static Future<ui.Image> decode(Uint8List bytes, int size) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final short = width < height ? width : height;
        if (short <= size) return const ui.TargetImageSize();
        return ui.TargetImageSize(
          width: width * size ~/ short,
          height: height * size ~/ short,
        );
      },
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<ui.Image> _load(Song song, int size, {bool ahead = false}) async {
    final small = size <= thumbSize;
    final file = File(p.join(_thumbs, '${song.cover}.png'));
    if (small) {
      try {
        final image = await decode(await file.readAsBytes(), size);
        unawaited(markUsed(file));
        return image;
      } on Exception {
        // Not made yet, or damaged
      }
    }
    return _slots.run(() async {
      final bytes = await read(song);
      if (bytes == null) throw StateError('No cover');
      final image = await decode(bytes, size);
      if (small) unawaited(_save(image.clone(), file));
      return image;
    }, last: ahead);
  }

  Future<void> _save(ui.Image image, File file) async {
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final part = File('${file.path}.${identityHashCode(image)}');
      await part.create(recursive: true);
      await part.writeAsBytes(data!.buffer.asUint8List());
      await part.rename(file.path);
    } on FileSystemException {
      // The cache is only a shortcut
    } finally {
      image.dispose();
    }
  }
}

class _Semaphore {
  _Semaphore(this._free);

  int _free;
  final _waiting = <Completer<void>>[];

  /// Runs [action] once there is room, or if it is to be [last], once nothing else waits.
  Future<T> run<T>(Future<T> Function() action, {bool last = false}) async {
    if (_free == 0) {
      final turn = Completer<void>();
      last ? _waiting.insert(0, turn) : _waiting.add(turn);
      await turn.future;
    } else {
      _free--;
    }
    try {
      return await action();
    } finally {
      // The latest request first: it is the one on screen
      _waiting.isEmpty ? _free++ : _waiting.removeLast().complete();
    }
  }
}

@immutable
class _CoverImage extends ImageProvider<_CoverImage> {
  const _CoverImage(
    this.song,
    this.size,
    this.covers, {
    this.shared = true,
    this.ahead = false,
  });

  final Song song;
  final int size;
  final Covers covers;

  /// Whether the songs of an album have this in common.
  final bool shared;

  /// Whether it is not on screen yet, so that those that are go first.
  final bool ahead;

  Object get _id => shared ? song.cover! : song.version;

  @override
  Future<_CoverImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _CoverImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(_read(key));

  Future<ImageInfo> _read(_CoverImage key) async {
    try {
      return ImageInfo(image: await covers._load(song, size, ahead: ahead));
    } on Object {
      // The cache would keep the failure, also for the other songs with this cover
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is _CoverImage && other._id == _id && other.size == size;

  @override
  int get hashCode => Object.hash(_id, size);
}

/// Colors for a song without a cover, always the same for the same song.
(Color, Color) placeholderColors(Song song) {
  final hue = (song.audioId.hashCode & 0xFFFF) % 360.0;
  return (
    HSLColor.fromAHSL(1, hue, 0.32, 0.52).toColor(),
    HSLColor.fromAHSL(1, (hue + 46) % 360, 0.38, 0.28).toColor(),
  );
}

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
          image: context.app.covers.sized(context, song, size, shared: shared),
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

/// The app's colors from one cover.
class CoverColors {
  CoverColors(this.seed)
    : light = _from(seed, Brightness.light),
      dark = _from(seed, Brightness.dark);

  /// The neutral colors, with those of the cover for what is to stand out.
  static ColorScheme _from(Color seed, Brightness brightness) {
    final cover = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    return neutralScheme(brightness).copyWith(
      primary: cover.primary,
      primaryContainer: cover.primaryContainer,
      secondaryContainer: cover.secondaryContainer,
      inversePrimary: cover.inversePrimary,
    );
  }

  final Color seed;
  final ColorScheme light;
  final ColorScheme dark;

  ColorScheme scheme(Brightness brightness) =>
      brightness == Brightness.light ? light : dark;

  /// For the floating lyrics, which are over anything, and so always light with a dark edge.
  Color get floating => dark.primary;
}

/// The color [ColorScheme.fromImageProvider] would seed its scheme with, from an RGBA image.
/// That one does this work on the UI thread, which it blocks for many frames.
@visibleForTesting
Future<int> seedOf(ByteData pixels) async {
  final colors = await QuantizerCelebi().quantize([
    for (var i = 0; i + 3 < pixels.lengthInBytes; i += 4)
      0xFF000000 | pixels.getUint32(i) >> 8,
  ], 128);
  return Score.score(
    colors.colorToCount,
    desired: 1,
    fallbackColorARGB: themeSeed.toARGB32(),
  ).first;
}

/// Everything the player draws from one cover.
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

  Artwork withLarge(ui.Image? large) => identical(large, this.large)
      ? this
      : Artwork(small, blurred, colors, cover: cover, large: large);
}

/// Keeps the artwork of the current song and its neighbors ready.
class ArtworkController extends ChangeNotifier {
  ArtworkController(this._covers, this._player, this._settings)
    : _colors = CoverColors(switch (_settings.coverSeed) {
        final seed? => Color(seed),
        null => themeSeed,
      }) {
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
    var seed = a;
    if (song.hasCover) {
      try {
        small = await _covers._small(song);
        var known = (await _covers._seeds)[song.cover];
        if (known == null) {
          if (_current == null &&
              _settings.coverSeed != null &&
              key == _wanted.keys.firstOrNull) {
            // With the colors of last time, as there is nothing else to show yet
            _ready[key] = Artwork(small, await _blur(small), _colors);
            _settle();
          }
          if (!_wanted.containsKey(key)) {
            // Gives way to the covers the queue is near now
            _loading.remove(key);
            return _update();
          }
          known = await _covers._findSeed(song.cover!, small);
        }
        seed = Color(known);
      } on Object {
        // Shown as a song without a cover
      }
    }
    final cover = small == null ? null : song.cover;
    small ??= await _placeholder(a, b);
    final before = _ready[key];
    _ready[key] = Artwork(
      small,
      before?.blurred ?? await _blur(small),
      CoverColors(seed),
      cover: cover,
      large: _ready[key]?.large,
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
        large = await _covers._load(song, _pixels);
      } on Object {
        // The small one stays
      }
      _enlarging.remove(song.version);
      if (_ready[song.version] case final artwork?) {
        _ready[song.version] = artwork.withLarge(
          large ?? artwork.large ?? artwork.small,
        );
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
    super.dispose();
  }
}
