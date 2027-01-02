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

final _home = Platform.environment['HOME']!;

void main() {
  for (final (platform, path, short) in [
    (TargetPlatform.android, '/storage/emulated/0/a/music', 'a/music'),
    (TargetPlatform.android, '/storage/emulated/0', 'Internal storage'),
    (TargetPlatform.android, '/storage/emulated', '/storage/emulated'),
    (
      TargetPlatform.android,
      '/storage/1A2B-3C4D/Music',
      'SD card (1A2B-3C4D)/Music',
    ),
    (TargetPlatform.linux, p.join(_home, 'Music'), '~/Music'),
    (TargetPlatform.linux, _home, '~'),
    (TargetPlatform.linux, '/mnt/music', '/mnt/music'),
  ]) {
    test('$path is $short on ${platform.name}', () {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(shortPath(path, l10n), short);
    });
  }

  group('the folder tree', () {
    const root = '/storage/emulated/0';
    late Settings settings;

    /// Shows the tree with the branch of anime open.
    Future<void> show(WidgetTester tester) async {
      settings = Settings();
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ListenableBuilder(
                listenable: settings,
                builder: (context, _) => FolderTree(
                  folders: const {
                    '$root/Music': 5,
                    '$root/Sync/anime/A/CDs/one': 2,
                    '$root/Sync/anime/A/CDs/two': 3,
                  },
                  settings: settings,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Sync'));
      await tester.pumpAndSettle();
    }

    Finder box(String name) => find.descendant(
      of: find.widgetWithText(ListTile, name),
      matching: find.byType(Checkbox),
    );

    Future<void> tap(WidgetTester tester, String name) async {
      await tester.tap(box(name));
      await tester.pumpAndSettle();
    }

    /// Whether everything in each folder is taken, or null for a part of it.
    Map<String, bool?> checked(WidgetTester tester, List<String> names) => {
      for (final name in names) name: tester.widget<Checkbox>(box(name)).value,
    };

    testWidgets('names its checkboxes for a screen reader', (tester) async {
      await show(tester);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });

    testWidgets('opens the only way down at once', (tester) async {
      await show(tester);
      expect(find.text('one'), findsOneWidget);
    });

    testWidgets('marks the folders above one left out as taken in part', (
      tester,
    ) async {
      await show(tester);
      await tap(tester, 'one');
      expect(checked(tester, ['one', 'two', 'anime', 'Internal storage']), {
        'one': false,
        'two': true,
        'anime': null,
        'Internal storage': null,
      });
    });

    testWidgets('leaves a folder out once all in it is', (tester) async {
      await show(tester);
      await tap(tester, 'one');
      await tap(tester, 'two');
      expect(checked(tester, ['anime', 'Music']), {
        'anime': false,
        'Music': true,
      });
    });

    testWidgets('takes all of a folder again with a tap on it', (tester) async {
      await show(tester);
      await tap(tester, 'one');
      await tap(tester, 'anime');
      expect(checked(tester, ['anime', 'one']), {'anime': true, 'one': true});
    });

    testWidgets('leaves out what is new in a folder left out', (tester) async {
      await show(tester);
      expect(settings.includesFolder('$root/Sync/anime/B'), isTrue);
      await tap(tester, 'anime');
      expect(settings.includesFolder('$root/Sync/anime/B'), isFalse);
    });
  });
}
