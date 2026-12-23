import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/drag_handle.dart';
import 'package:nazuna/ui/shell.dart';

import 'ui_support.dart';

void main() {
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

  testWidgets('the handle in the queue moves songs, and turns the page', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), copies: 4);
    final sheet = tester.state<ShellState>(find.byType(Shell)).sheet;
    sheet.expand();
    sheet.page = PlayerPage.queue;
    await settle(tester);
    List<Object> order() => [...app.player.queue.items];

    var before = order();
    await drag(tester, const [Offset(0, 110)]);
    expect(order(), isNot(before), reason: 'straight down');
    before = order();
    await drag(tester, const [Offset(-60, 110)]);
    expect(order(), isNot(before), reason: 'mostly down');
    before = order();
    await drag(tester, const [Offset(0, 110), Offset(-200, 0)]);
    expect(order(), isNot(before), reason: 'down, then sideways');
    expect(sheet.page, PlayerPage.queue);

    before = order();
    await drag(tester, const [Offset(-250, 20)]);
    expect(order(), before);
    expect(sheet.page, PlayerPage.cover);
    await stop(tester);
  });

  for (final size in const [Size(412, 892), Size(1180, 760)]) {
    testWidgets('a mouse may start sideways at $size', (tester) async {
      await start(tester, size, copies: 4);
      final sheet = tester.state<ShellState>(find.byType(Shell)).sheet;
      sheet.expand();
      sheet.page = PlayerPage.queue;
      await settle(tester);
      for (final kind in [
        PointerDeviceKind.mouse,
        // Where no page turns, a finger may too
        if (size.width > 1000) PointerDeviceKind.touch,
      ]) {
        final before = [...app.player.queue.items];
        await drag(tester, const [Offset(-30, 5), Offset(0, 110)], kind: kind);
        expect(app.player.queue.items, isNot(before), reason: '$kind');
      }
      expect(sheet.page, PlayerPage.queue);
      await stop(tester);
    });
  }

  testWidgets('the handle of a playlist moves it, and turns the tab', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    app.collections
      ..createPlaylist('One')
      ..createPlaylist('Two')
      ..createPlaylist('Three');
    await settle(tester);
    await tester.ensureVisible(find.text('Playlists'));
    await settle(tester);
    await tester.tap(find.text('Playlists'));
    await settle(tester);
    List<String> names() => [for (final p in app.collections.playlists) p.name];

    final before = names();
    await drag(tester, const [Offset(0, 110)]);
    expect(names(), isNot(before));
    final moved = names();
    await drag(tester, const [Offset(300, 20)]);
    expect(names(), moved);
    expect(find.byType(DragHandle).hitTestable(), findsNothing);
    await stop(tester);
  });
}
