import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/drag_handle.dart';
import 'package:nazuna/ui/l10n.dart';

import 'ui_support.dart';

/// Drags the handle of the first row by [moves], one after another.
Future<void> drag(
  WidgetTester tester,
  List<Offset> moves, {
  PointerDeviceKind kind = PointerDeviceKind.touch,
}) async {
  final finger = await tester.startGesture(
    tester.getCenter(find.byType(DragHandle).hitTestable().first),
    kind: kind,
  );
  for (final move in moves) {
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(move / 10);
      await tester.pump(const Duration(milliseconds: 16));
    }
  }
  await tester.pump(const Duration(milliseconds: 300));
  await finger.up();
  await settle(tester);
}

void main() {
  group('within pages', () {
    late PageController pages;
    late List<int> rows;

    /// A list to reorder, with a page to swipe to on its right.
    Future<void> show(WidgetTester tester) async {
      pages = PageController();
      addTearDown(pages.dispose);
      rows = [0, 1, 2, 3];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Material(
            child: PageView(
              controller: pages,
              children: [
                StatefulBuilder(
                  builder: (_, setState) => ReorderableListView(
                    buildDefaultDragHandles: false,
                    onReorderItem: (from, to) =>
                        setState(() => rows.insert(to, rows.removeAt(from))),
                    children: [
                      for (final (i, row) in rows.indexed)
                        Row(
                          key: ValueKey(row),
                          children: [
                            Expanded(child: Text('$row')),
                            DragHandle(index: i),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(),
              ],
            ),
          ),
        ),
      );
    }

    for (final (name, moves, kind) in const [
      ('straight down', [Offset(0, 110)], PointerDeviceKind.touch),
      ('mostly down', [Offset(-60, 110)], PointerDeviceKind.touch),
      (
        'down, then sideways',
        [Offset(0, 110), Offset(-400, 0)],
        PointerDeviceKind.touch,
      ),
      (
        'sideways with a mouse, then down',
        [Offset(-30, 5), Offset(0, 110)],
        PointerDeviceKind.mouse,
      ),
    ]) {
      testWidgets('a drag $name moves the row', (tester) async {
        await show(tester);
        await drag(tester, moves, kind: kind);
        expect(rows.first, isNot(0));
        expect(pages.page, 0);
      });
    }

    testWidgets('a swipe sideways turns the page', (tester) async {
      await show(tester);
      await drag(tester, const [Offset(-600, 20)]);
      expect(rows, [0, 1, 2, 3]);
      expect(pages.page, 1);
    });
  });

  testApp('the handle in the queue moves songs, and turns the page', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), copies: 4);
    final sheet = shellOf(tester).sheet;
    sheet.expand();
    sheet.page = PlayerPage.queue;
    await settle(tester);
    List<Object> order() => [...app.player.queue.items];

    final before = order();
    await drag(tester, const [Offset(0, 110)]);
    final moved = order();
    expect(moved, isNot(before));
    expect(sheet.page, PlayerPage.queue);
    await drag(tester, const [Offset(-250, 20)]);
    expect(order(), moved);
    expect(sheet.page, PlayerPage.cover);
  });

  testApp('the handle of a playlist moves it', (tester) async {
    await start(tester, const Size(412, 892));
    app.collections
      ..createPlaylist('One')
      ..createPlaylist('Two');
    await tester.pump();
    await tester.ensureVisible(find.text('Playlists'));
    await settle(tester);
    await tester.tap(find.text('Playlists'));
    await settle(tester);
    await drag(tester, const [Offset(0, 110)]);
    expect([for (final p in app.collections.playlists) p.name], ['Two', 'One']);
  });
}
