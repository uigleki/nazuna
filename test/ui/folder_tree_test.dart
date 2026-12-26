// The tree is of Android's folders, whose paths Windows would write its own way.
@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/l10n.dart';
import 'package:nazuna/ui/settings/folder_tree.dart';
import 'package:path/path.dart' as p;

void main() {
  test('paths leave out the start the whole device shares', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final l10n = lookupAppLocalizations(const Locale('en'));
    final home = Platform.environment['HOME']!;
    for (final (platform, path, short) in [
      (TargetPlatform.android, '/storage/emulated/0/a/music', 'a/music'),
      (TargetPlatform.android, '/storage/emulated/0', l10n.internalStorage),
      (TargetPlatform.android, '/storage/emulated', '/storage/emulated'),
      (
        TargetPlatform.android,
        '/storage/1A2B-3C4D/Music',
        '${l10n.sdCard('1A2B-3C4D')}/Music',
      ),
      (TargetPlatform.linux, p.join(home, 'Music'), '~/Music'),
      (TargetPlatform.linux, home, '~'),
      (TargetPlatform.linux, '/mnt/music', '/mnt/music'),
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      expect(shortPath(path, l10n), short);
    }
  });

  testWidgets('the folder tree checks whole branches', (tester) async {
    final settings = Settings();
    const root = '/storage/emulated/0';
    const folders = {
      '$root/Music': 5,
      '$root/Sync/anime/A/CDs/one': 2,
      '$root/Sync/anime/A/CDs/two': 3,
    };
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: settings,
              builder: (context, _) => FolderTree(
                folders: folders,
                settings: settings,
                onChanged: () {},
              ),
            ),
          ),
        ),
      ),
    );
    bool? state(String name) => tester
        .widget<Checkbox>(
          find.descendant(
            of: find.widgetWithText(ListTile, name),
            matching: find.byType(Checkbox),
          ),
        )
        .value;
    Future<void> check(String name) async {
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, name),
          matching: find.byType(Checkbox),
        ),
      );
      await tester.pumpAndSettle();
    }

    expect(find.text('Internal storage'), findsOneWidget);
    expect(find.text('one'), findsNothing);
    await tester.tap(find.text('Sync'));
    await tester.pumpAndSettle();
    expect(find.text('one'), findsOneWidget, reason: 'single children open');

    await check('one');
    expect(state('one'), isFalse);
    expect(state('two'), isTrue);
    expect(state('anime'), isNull);
    expect(state('Internal storage'), isNull);
    await check('two');
    expect(state('anime'), isFalse);
    await check('one');
    await check('two');
    expect(state('Internal storage'), isTrue);
    expect(settings.includesFolder('$root/Sync/anime/B'), isTrue);
    await check('one');
    await check('anime');
    expect(state('anime'), isTrue);
    expect(state('one'), isTrue);
    await check('anime');
    expect(state('two'), isFalse);
    expect(state('Sync'), isFalse);
    expect(state('Music'), isTrue);
    expect(settings.includesFolder('$root/Sync/anime/B'), isFalse);
    await tester.pump(const Duration(seconds: 2));
  });
}
