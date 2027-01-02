import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/cache.dart';
import 'package:path/path.dart' as p;

import '../support/data.dart';

void main() {
  late Directory cache;
  setUp(() => cache = temporaryFolder());

  /// Leaves a file of ten bytes called [name] in the cache, last used at [used].
  File keep(String name, DateTime used) => File(p.join(cache.path, name))
    ..writeAsBytesSync(Uint8List(10))
    ..setLastModifiedSync(used);

  Future<void> trim(Set<String> names, {int limit = 1000}) =>
      trimCache(cache.path, names: names, extension: '.png', limit: limit);

  List<String> left() => [
    for (final file in cache.listSync()) p.basename(file.path),
  ];

  test('a full cache loses what was used longest ago', () async {
    final oldest = keep('a.png', DateTime(2026));
    keep('b.png', DateTime(2026, 2));
    keep('c.png', DateTime(2026, 3));
    await markUsed(oldest);
    await trim({'a', 'b', 'c'}, limit: 20);
    expect(left(), unorderedEquals(['a.png', 'c.png']));
  });

  test('a cache loses at once what no song needs', () async {
    keep('kept.png', DateTime(2026));
    keep('orphan.png', DateTime(2026));
    await trim({'kept'});
    expect(left(), ['kept.png']);
  });

  test('a cache loses what a crash left half written', () async {
    keep('a.part', DateTime(2026));
    await trim({'a'});
    expect(left(), isEmpty);
  });

  test('what is written meanwhile stays, as its song may be new', () async {
    keep('new.png', DateTime.now().add(const Duration(minutes: 1)));
    await trim(const {});
    expect(left(), ['new.png']);
  });

  test('a cache not made yet has nothing to lose', () async {
    cache.deleteSync();
    await trim(const {});
    expect(cache.existsSync(), isFalse);
    // For the folder to be deleted again at the end
    cache.createSync();
  });
}
