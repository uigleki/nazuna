import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/database.dart';
import 'package:nazuna/library/library.dart';
import 'package:nazuna/model/song.dart';
import 'package:path/path.dart' as p;

import 'fakes.dart';
import 'songs.dart';

/// A database of its own for the test.
Database memoryDatabase() {
  final database = Database(NativeDatabase.memory());
  addTearDown(database.close);
  return database;
}

/// The library of the music in [folder], once it is scanned.
Future<Library> scanned(Database database, String folder) async {
  final library = Library(database, FolderSource(folder));
  addTearDown(library.dispose);
  await library.start();
  return library;
}

/// A temporary folder of its own for the test, deleted after everything that was set up in it later.
Directory temporaryFolder() {
  final folder = Directory.systemTemp.createTempSync('nazuna');
  addTearDown(() => _delete(folder));
  return folder;
}

/// Deletes [directory], which Windows refuses until every file in it is closed.
Future<void> _delete(Directory directory) async {
  final clock = Stopwatch()..start();
  while (true) {
    try {
      return directory.deleteSync(recursive: true);
    } on FileSystemException {
      if (clock.elapsed > const Duration(seconds: 10)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
}

/// The library of [songs] without files, which it knows as if their disk were away.
Future<Library> libraryOf(Database database, List<Song> songs) async {
  await database.addFiles(songs);
  return scanned(database, '/music');
}

/// Copies the file [name] of the fixtures to [path], and returns that.
String copyFixture(String name, String path) {
  final file = File(path)..parent.createSync(recursive: true);
  File('test/fixtures/$name').copySync(file.path);
  return file.path;
}

/// Writes the bytes of the fixture [name] as [change] leaves them to a file of its own, and returns its path.
String alteredFixture(String name, List<int> Function(List<int> bytes) change) {
  final file = File(copyFixture(name, p.join(temporaryFolder().path, name)));
  file.writeAsBytesSync(change([...file.readAsBytesSync()]));
  return file.path;
}

/// A time within a millisecond of [time], which samples can't tell apart.
Matcher about(Duration time) => within<Duration>(
  distance: const Duration(milliseconds: 1).inMicroseconds,
  from: time,
  distanceFunction: (a, b) => (a - b).inMicroseconds.abs(),
);

extension FindByPath on Library {
  Song? byPath(String path) => songs.where((s) => s.path == path).firstOrNull;
}

/// Waits for [done] to hold, which work in other isolates may take a while to make true.
Future<void> until(bool Function() done) async {
  final waited = Stopwatch()..start();
  while (!done()) {
    if (waited.elapsed > const Duration(seconds: 10)) fail('Waited in vain');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
