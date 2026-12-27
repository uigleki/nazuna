import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../model/song.dart';
import 'tagged_song.dart';
import 'tags/read_tags.dart';

const audioExtensions = {
  '.flac', '.mp3', '.m4a', '.m4b', '.mp4', '.aac', '.alac', //
  '.opus', '.ogg', '.oga', '.wav',
};

class ScanResult {
  const ScanResult(this.songs, this.directories, {required this.done});

  final List<Song> songs;

  /// The directories to watch for changes: every one visited, or on Windows, where a watch covers what is below it, those no other one covers.
  final List<String> directories;

  /// False for a partial result sent while the scan goes on.
  final bool done;
}

class ScanRequest {
  const ScanRequest({
    this.roots = const [],
    this.files,
    this.known = const {},
    this.pause = const Duration(milliseconds: 400),
  });

  final List<String> roots;

  /// Files found by the system's media library, used instead of [roots].
  final List<String>? files;

  /// Songs from the last scan by path.
  /// Unchanged files are not read again.
  final Map<String, Song> known;

  /// The least time between partial results.
  final Duration pause;
}

/// Scans in another isolate, sending partial results for slow first scans.
/// Files that are new or changed come as [Song.unidentified].
Stream<ScanResult> scan(ScanRequest request) {
  final port = ReceivePort();
  late final StreamController<ScanResult> out;
  Isolate? isolate;
  out = StreamController(
    onListen: () async {
      port.listen((message) {
        if (message is ScanResult) {
          out.add(message);
          if (!message.done) return;
        } else {
          out.addError(Exception('Scan failed: $message'));
        }
        port.close();
        out.close();
      });
      isolate = await Isolate.spawn(_entry, (
        port.sendPort,
        request,
      ), onError: port.sendPort);
    },
    onCancel: () {
      isolate?.kill();
      port.close();
    },
  );
  return out.stream;
}

void _entry((SendPort, ScanRequest) message) {
  final (port, request) = message;
  final clock = Stopwatch()..start();
  port.send(
    scanSync(
      request,
      onProgress: (songs) {
        // Taking in a partial result costs more the longer it is
        final pause = request.pause * (1 + songs.length / 2000);
        if (request.known.isNotEmpty || clock.elapsed < pause) {
          return;
        }
        clock.reset();
        port.send(ScanResult(List.of(songs), const [], done: false));
      },
    ),
  );
}

ScanResult scanSync(
  ScanRequest request, {
  void Function(List<Song> songs)? onProgress,
}) {
  final directories = <String>[];
  final paths = <String>[];
  final unreadable = <String>[];
  if (request.files case final files?) {
    paths.addAll(files);
  } else {
    for (final root in request.roots) {
      _walk(root, {}, directories, paths, unreadable);
    }
  }
  // A disk that is not mounted right now takes nothing out of the library.
  final songs = [
    for (final song in request.known.values)
      if (unreadable.any((d) => p.isWithin(d, song.path))) song,
  ];
  final seen = <String>{};
  for (final path in paths) {
    try {
      final real = File(path).resolveSymbolicLinksSync();
      if (!seen.add(real)) continue;
      final stat = File(real).statSync();
      final modified = stat.modified.toUtc();
      final known = request.known[path];
      if (known != null && known.version == (path, stat.size, modified)) {
        songs.add(known);
      } else {
        final tags = readTags(path, withPicture: true);
        songs.add(
          songFromTags(
            tags: tags,
            path: path,
            size: stat.size,
            modified: modified,
          ),
        );
      }
    } on FileSystemException {
      // Gone or unreadable since it was listed
      continue;
    } on Exception {
      continue;
    } on RangeError {
      // Truncated or damaged beyond reading
      continue;
    }
    onProgress?.call(songs);
  }
  return ScanResult(songs, directories, done: true);
}

/// The song in the file at [path], which is [known] if that is still the same.
/// Null if the file can't be read.
Song? readSong(String path, {Song? known}) {
  try {
    final stat = File(path).statSync();
    final modified = stat.modified.toUtc();
    if (known != null && known.version == (path, stat.size, modified)) {
      return known;
    }
    return songFromTags(
      tags: readTags(path, withPicture: true),
      path: path,
      size: stat.size,
      modified: modified,
    );
  } on Exception {
    // Gone since it was listed, or not to be read
    return null;
  } on RangeError {
    // Truncated or damaged beyond reading
    return null;
  }
}

/// The trash, old versions, and caches of other programs, but not albums and bands such as `...And Justice for All` and `.38 Special`.
final _hiddenFolder = RegExp(r'^\.[^.\d]');

void _walk(
  String directory,
  Set<String> ancestors,
  List<String> directories,
  List<String> files,
  List<String> unreadable,
) {
  final String real;
  final List<String> names;
  try {
    real = Directory(directory).resolveSymbolicLinksSync();
    if (ancestors.contains(real)) return;
    names = [
      for (final entity in Directory(directory).listSync(followLinks: false))
        entity.path,
    ]..sort();
  } on FileSystemException {
    unreadable.add(directory);
    return;
  }
  // On Windows, a watch on a directory keeps those above it from being renamed.
  if (!Platform.isWindows ||
      ancestors.isEmpty ||
      FileSystemEntity.isLinkSync(directory)) {
    directories.add(directory);
  }
  for (final path in names) {
    final name = p.basename(path);
    // What macOS keeps beside each file on disks of other systems
    if (name.startsWith('._')) continue;
    final type = FileSystemEntity.typeSync(path);
    if (type == FileSystemEntityType.directory) {
      if (_hiddenFolder.hasMatch(name)) continue;
      _walk(path, {...ancestors, real}, directories, files, unreadable);
    } else if (type == FileSystemEntityType.file &&
        audioExtensions.contains(p.extension(path).toLowerCase())) {
      files.add(path);
    } else if (type == FileSystemEntityType.notFound &&
        FileSystemEntity.isLinkSync(path)) {
      unreadable.add(path);
    }
  }
}
