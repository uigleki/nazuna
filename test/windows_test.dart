@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/store.dart';
import 'package:nazuna/platform/known_folders.dart';
import 'package:nazuna/playback/analyzer.dart';
import 'package:path/path.dart' as p;

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('finds the folders of the user', () {
    for (final folder in KnownFolder.values) {
      expect(p.isAbsolute(folder.path), isTrue, reason: folder.name);
    }
    expect(KnownFolder.roamingAppData.path, Platform.environment['APPDATA']);
    expect(KnownFolder.localAppData.path, Platform.environment['LOCALAPPDATA']);
  });

  test('plays from a drive and from a network share', () async {
    final temp = Directory.systemTemp.createTempSync('nazuna');
    addTearDown(() => temp.deleteSync(recursive: true));
    final song = p.join(temp.path, '100% #試聴.flac');
    File('test/fixtures/song.flac').copySync(song);
    final share = '\\\\localhost\\${song[0]}\$${song.substring(2)}';
    for (final path in [song, share]) {
      final out = File(p.join(temp.path, 'out'));
      await decodeWithMpv(path, out.path);
      expect(out.lengthSync(), greaterThan(0), reason: path);
      out.deleteSync();
    }
  });

  test('replaces a file that another program has open for a moment', () async {
    final temp = Directory.systemTemp.createTempSync('nazuna');
    addTearDown(() => delete(temp));
    final file = JsonFile(p.join(temp.path, 'settings.json'));
    await file.write(1);
    final open = await File(file.path).open();
    final written = file.write(2);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await open.close();
    await written;
    expect(await file.read(), 2);
  });
}
