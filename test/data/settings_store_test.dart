import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/settings_store.dart';
import 'package:path/path.dart' as p;

import '../support/data.dart';

void main() {
  late File file;
  setUp(
    () =>
        file = File(p.join(temporaryFolder().path, 'shared_preferences.json')),
  );

  /// The settings as the next run of the app reads them from [file].
  Future<Settings> open() async {
    final settings = Settings(SettingsFile(file.path));
    await settings.load();
    return settings;
  }

  test('a file as shared_preferences left it is read', () async {
    file.writeAsStringSync('{"theme":"dark","folders":["/s"]}');
    final settings = await open();
    expect(settings.theme, ThemeChoice.dark);
    expect(settings.folders, ['/s']);
  });

  test('the file changes only in what was set', () async {
    file.writeAsStringSync('{"theme":"dark","folders":["/s"],"later":1}');
    final settings = await open();
    settings
      ..language = 'ja'
      ..setFolders(null)
      ..volume = 0.3
      ..volume = 0.5;
    await settings.settled;
    expect(jsonDecode(file.readAsStringSync()), {
      'theme': 'dark',
      'later': 1,
      'language': 'ja',
      'volume': 0.5,
    });
  });

  test('saving leaves no other file behind', () async {
    final settings = await open();
    settings.language = 'ja';
    await settings.settled;
    expect(file.parent.listSync(), hasLength(1));
  });

  group('a write that fails', () {
    late Settings settings;
    late Directory blocked;

    setUp(() async {
      settings = await open();
      settings.language = 'ja';
      await settings.settled;
      blocked = Directory('${file.path}.part')..createSync();
      settings.fades = true;
      await settings.settled;
    });

    test('leaves the file as it was', () async {
      final next = await open();
      expect((next.language, next.fades), ('ja', false));
    });

    test('is tried again', () async {
      blocked.deleteSync();
      await settings.settled;
      expect((await open()).fades, isTrue);
    });
  });

  for (final (what, content) in [
    ('an empty file', <int>[]),
    ('a file that is no text', [0xff, 0xfe]),
    ('a file with something else', utf8.encode('[]')),
  ]) {
    test('$what is kept aside', () async {
      file.writeAsBytesSync(content);
      expect((await open()).theme, ThemeChoice.system);
      expect(file.existsSync(), isFalse);
      expect(File('${file.path}.damaged').readAsBytesSync(), content);
    });
  }
}
