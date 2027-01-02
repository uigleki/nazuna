import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/system_gestures.dart';

const _insets = FakeViewPadding(left: 30, right: 30, bottom: 32);

void main() {
  late PageController pages;
  late ScrollController list;
  late int taps;

  /// Three pages to swipe between, each a list to scroll.
  Future<void> show(WidgetTester tester) async {
    pages = PageController(initialPage: 1);
    list = ScrollController();
    addTearDown(pages.dispose);
    addTearDown(list.dispose);
    taps = 0;
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1
      ..systemGestureInsets = _insets;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => SystemGestures(child: child!),
        home: PageView(
          controller: pages,
          children: [
            const SizedBox(),
            GestureDetector(
              onTap: () => taps++,
              child: ListView.builder(
                controller: list,
                itemExtent: 100,
                itemBuilder: (_, i) => Text('$i'),
              ),
            ),
            const SizedBox(),
          ],
        ),
      ),
    );
  }

  Future<void> drag(
    WidgetTester tester,
    Offset from,
    Offset by, {
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    await tester.dragFrom(from, by, kind: kind);
    await tester.pumpAndSettle();
  }

  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.stylus]) {
    testWidgets('leaves a ${kind.name} that begins at an edge to the system', (
      tester,
    ) async {
      await show(tester);
      for (final (from, by) in const [
        (Offset(27, 300), Offset(250, 0)),
        (Offset(375, 300), Offset(-250, 0)),
        (Offset(100, 780), Offset(250, 0)),
        (Offset(200, 780), Offset(0, -400)),
      ]) {
        await drag(tester, from, by, kind: kind);
        expect(pages.page, 1, reason: '$from');
        expect(list.offset, 0, reason: '$from');
      }
    });
  }

  testWidgets('leaves drags beside the edges to the app', (tester) async {
    await show(tester);
    await drag(tester, const Offset(340, 300), const Offset(-250, 0));
    expect(pages.page, 2);
  });

  testWidgets('leaves taps at the edges to the app', (tester) async {
    await show(tester);
    await tester.tapAt(const Offset(200, 780));
    expect(taps, 1);
  });

  testWidgets('leaves scrolling at the sides to the app', (tester) async {
    await show(tester);
    await drag(tester, const Offset(10, 600), const Offset(0, -300));
    expect(list.offset, greaterThan(0));
  });
}
