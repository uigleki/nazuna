import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

/// Deletes the files used longest ago until [directory] holds at most [limit] bytes, and whatever a crash left half written.
/// A finished file ends in [extension].
Future<void> trimCache(
  String directory, {
  required String extension,
  required int limit,
}) {
  final now = DateTime.now();
  return Isolate.run(() {
    final kept = <(File, FileStat)>[];
    try {
      for (final file in Directory(directory).listSync().whereType<File>()) {
        final stat = file.statSync();
        if (p.extension(file.path) == extension) {
          kept.add((file, stat));
        } else if (stat.modified.isBefore(now)) {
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
