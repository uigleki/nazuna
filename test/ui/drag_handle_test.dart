import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/drag_handle.dart';
import 'package:nazuna/ui/l10n.dart';

import '../ui_support.dart';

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
        await dragHandle(tester, moves, kind: kind);
        expect(rows.first, isNot(0));
        expect(pages.page, 0);
      });
    }

    testWidgets('a swipe sideways turns the page', (tester) async {
      await show(tester);
      await dragHandle(tester, const [Offset(-600, 20)]);
      expect(rows, [0, 1, 2, 3]);
      expect(pages.page, 1);
    });
  });
}
