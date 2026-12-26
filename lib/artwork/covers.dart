import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../data/cache.dart';
import '../data/database.dart';
import '../library/tags/read_tags.dart';
import '../model/song.dart';
import 'colors.dart';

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

  int _busy = 0;

  /// Whether no cover is being read or saved, or waits for that.
  @visibleForTesting
  bool get idle => _busy == 0 && !_reading && !_seeding;

  Future<T> _track<T>(Future<T> Function() work) async {
    _busy++;
    try {
      return await work();
    } finally {
      _busy--;
    }
  }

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
  Future<ui.Image> small(Song song) async {
    try {
      return await _shared(_CoverImage(song, thumbSize, this));
    } on Object {
      // Perhaps read from another song of the album, whose file is gone
      return load(song, thumbSize);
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
    required double side,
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

  /// The color of the cover with the ID [cover], if it was found before.
  Future<int?> knownSeed(String cover) async => (await _seeds)[cover];

  /// The color of [image], the cover with the ID [cover], which takes long to find.
  Future<int> findSeed(String cover, ui.Image image) async {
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
        final image = await load(song, thumbSize, ahead: true);
        await findSeed(cover, image);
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

  /// The cover of [song], whose shorter side is [size] pixels if it is that large.
  /// Unless it is read [ahead], it goes before what waited longer.
  Future<ui.Image> load(Song song, int size, {bool ahead = false}) =>
      _track(() => _load(song, size, ahead: ahead));

  Future<ui.Image> _load(Song song, int size, {required bool ahead}) async {
    final small = size <= thumbSize;
    final file = File(p.join(_thumbs, '${song.cover}.png'));
    if (small) {
      try {
        final image = await decode(await file.readAsBytes(), size);
        unawaited(_track(() => markUsed(file)));
        return image;
      } on Exception {
        // Not made yet, or damaged
      }
    }
    return _slots.run(() async {
      final bytes = await read(song);
      if (bytes == null) throw StateError('No cover');
      final image = await decode(bytes, size);
      if (small) unawaited(_track(() => _save(image.clone(), file)));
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
      return ImageInfo(image: await covers.load(song, size, ahead: ahead));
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
