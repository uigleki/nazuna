// The tree is of Android's folders, whose paths Windows would write its own way.
@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/data/store.dart';
import 'package:nazuna/ui/folder_tree.dart';
import 'package:nazuna/ui/l10n.dart';

void main() {
  testWidgets('the folder tree checks whole branches', (tester) async {
    final dir = Directory.systemTemp.createTempSync('nazuna');
    addTearDown(() => dir.deleteSync(recursive: true));
    final settings = Settings(JsonFile('${dir.path}/settings.json'));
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
