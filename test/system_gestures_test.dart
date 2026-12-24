import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/shell.dart';

import 'ui_support.dart';

void main() {
  Future<ShellState> open(WidgetTester tester) async {
    await start(tester, const Size(412, 892), copies: 20);
    tester.view.systemGestureInsets = const FakeViewPadding(
      left: 30,
      right: 30,
      bottom: 32,
    );
    await settle(tester);
    return tester.state<ShellState>(find.byType(Shell));
  }

  /// A drag the system takes over halfway, as it does for gestures of its own.
  Future<void> taken(
    WidgetTester tester,
    Offset from,
    Offset by, {
    PointerDeviceKind kind = PointerDeviceKind.touch,
  }) async {
    final finger = await tester.startGesture(from, kind: kind);
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(by / 10);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.cancel();
    await settle(tester);
  }

  testWidgets('the player leaves the edges to the system', (tester) async {
    final shell = await open(tester);
    final song = app.player.song;
    await taken(tester, const Offset(390, 850), const Offset(-250, 0));
    await taken(tester, const Offset(200, 870), const Offset(-150, 0));
    expect(app.player.song, song, reason: 'the mini player');
    await taken(tester, const Offset(200, 870), const Offset(0, -400));
    expect(shell.sheet.isOpen, isFalse);

    shell.sheet.expand();
    await settle(tester);
    for (final (from, by) in const [
      (Offset(27, 300), Offset(250, 0)),
      (Offset(385, 300), Offset(-250, 0)),
      (Offset(100, 870), Offset(250, 0)),
      (Offset(300, 870), Offset(-250, 0)),
    ]) {
      for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.stylus]) {
        await taken(tester, from, by, kind: kind);
        expect(shell.sheet.page, PlayerPage.cover, reason: '$from $kind');
      }
    }
    expect(shell.sheet.isOpen, isTrue);
    await taken(tester, const Offset(340, 300), const Offset(-250, 0));
    expect(shell.sheet.page, PlayerPage.lyrics);
    await stop(tester);
  });

  testWidgets('the library leaves the edges to the system', (tester) async {
    await open(tester);
    final tabs = tester.widget<TabBarView>(find.byType(TabBarView)).controller!;
    await taken(tester, const Offset(385, 400), const Offset(-250, 0));
    await taken(tester, const Offset(300, 885), const Offset(-250, 0));
    expect(tabs.index, 0);
    await taken(tester, const Offset(340, 400), const Offset(-250, 0));
    expect(tabs.index, 1);
    await stop(tester);
  });

  testWidgets('taps and scrolling still work at the edges', (tester) async {
    final shell = await open(tester);
    final list = find.byType(Scrollable).hitTestable();
    double at() => [
      for (final s in tester.stateList<ScrollableState>(list))
        if (s.position.axis == Axis.vertical) s.position.pixels,
    ].first;
    final before = at();
    await tester.dragFrom(const Offset(10, 600), const Offset(0, -300));
    await settle(tester);
    expect(at(), greaterThan(before));
    await tester.tapAt(const Offset(150, 868));
    await settle(tester);
    expect(shell.sheet.isOpen, isTrue);
    await stop(tester);
  });
}
