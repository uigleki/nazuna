import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

/// Deletes what is not for any of [names] from [directory], whatever a crash left half written, and then the files used longest ago until the rest takes at most [limit] bytes.
/// A file is named after what it is for, and ends in [extension] once finished.
Future<void> trimCache(
  String directory, {
  required Set<String> names,
  required String extension,
  required int limit,
}) {
  final now = DateTime.now();
  return Isolate.run(() {
    final kept = <(File, FileStat)>[];
    try {
      for (final file in Directory(directory).listSync().whereType<File>()) {
        final stat = file.statSync();
        final wanted =
            p.extension(file.path) == extension &&
            names.contains(p.basenameWithoutExtension(file.path));
        // Something new since is for a song that [names] can't have yet
        if (wanted || !stat.modified.isBefore(now)) {
          kept.add((file, stat));
        } else {
          _delete(file);
        }
      }
    } on FileSystemException {
      // Nothing cached yet
      return;
    }
    kept.sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
    var size = 0;
    for (final (file, stat) in kept) {
      size += stat.size;
      if (size > limit) _delete(file);
    }
  });
}

/// Keeps [file] from being the next one [trimCache] deletes.
Future<void> markUsed(File file) async {
  try {
    await file.setLastModified(DateTime.now());
  } on FileSystemException {
    // Deleted since
  }
}

void _delete(File file) {
  try {
    file.deleteSync();
  } on FileSystemException {
    // In use on Windows, so left for the next time
  }
}
