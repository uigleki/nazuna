import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/drag_handle.dart';
import 'package:nazuna/ui/l10n.dart';

import '../support/app_tester.dart';

void main() {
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
      await tester.dragHandle(moves, kind: kind);
      expect(rows.first, isNot(0));
      expect(pages.page, 0);
    });
  }

  testWidgets('a finger that rests on it lifts the row', (tester) async {
    await show(tester);
    final row = find.text('0');
    final rest = tester.getTopLeft(row).dy;
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(DragHandle).first),
    );
    await tester.pump(const Duration(seconds: 1));
    const move = kTouchSlop - 1;
    await finger.moveBy(const Offset(0, move));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getTopLeft(row).dy, closeTo(rest + move, 2));
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a swipe sideways turns the page', (tester) async {
    await show(tester);
    await tester.dragHandle(const [Offset(-600, 20)]);
    expect(rows, [0, 1, 2, 3]);
    expect(pages.page, 1);
  });
}
