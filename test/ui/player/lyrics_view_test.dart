import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/library/lyrics.dart';
import 'package:nazuna/ui/player/lyrics_view.dart';

import '../../support/app_tester.dart';
import '../../support/songs.dart';

void main() {
  final view = find.byType(LyricsView);

  /// The view of [count] lines, one for every second.
  LyricsView lines(int count) => LyricsView(
    song: song('a'),
    lyrics: Lyrics.parse(
      [for (var i = 0; i < count; i++) '[00:$i.00]Line $i'].join('\n'),
    )!,
    style: const TextStyle(fontSize: 24),
    plainStyle: const TextStyle(fontSize: 16),
  );

  testApp('a tap on a line seeks to it, and plays on', (tester, app) async {
    await app.showPart(() => lines(9));
    await tester.tap(find.bySemanticsLabel('Line 3'));
    await tester.pump();
    expect(app.player.position, const Duration(seconds: 3));
    expect(app.player.playing, isTrue);
  });

  testApp('a tap that stops gliding lyrics does not seek', (tester, app) async {
    await app.showPart(() => lines(60));
    await tester.fling(view, const Offset(0, -200), 2000);
    await tester.pumpFrames120(10);
    await tester.tap(view);
    await tester.pumpAndSettle();
    expect(app.player.position, Duration.zero);
  });

  testApp('the lines show their times only while scrolled by hand', (
    tester,
    app,
  ) async {
    await app.showPart(() => lines(2));
    final times = find.descendant(of: view, matching: find.byType(Flow));
    expect(times, isNot(paints..paragraph()));
    await tester.drag(view, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(times, paints..paragraph());
    await app.tap(find.text('Current line'));
    expect(times, isNot(paints..paragraph()));
  });

  testApp('the wheel scrolls the lines', (tester, app) async {
    await app.showPart(() => lines(60));
    final line = find.bySemanticsLabel('Line 9');
    final before = tester.getTopLeft(line).dy;
    final mouse = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(view));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(line).dy, lessThan(before));
  });

  testApp('lyrics fill a view that grows before they are all laid out', (
    tester,
    app,
  ) async {
    final shown = ValueNotifier<double?>(null);
    addTearDown(shown.dispose);
    await app.showPart(
      () => ValueListenableBuilder(
        valueListenable: shown,
        builder: (_, height, _) => height == null
            ? const SizedBox()
            : SizedBox(height: height, child: lines(60)),
      ),
    );
    final line = find.bySemanticsLabel('Line 9');
    shown.value = 100;
    await tester.pump();
    expect(line, findsNothing);
    shown.value = 700;
    await tester.pump();
    expect(line, findsOneWidget);
  });

  testApp('lyrics without times can be read', (tester, app) async {
    await app.showPart(
      () => LyricsView(
        song: song('a'),
        lyrics: Lyrics.parse('One\nTwo')!,
        style: const TextStyle(fontSize: 24),
        plainStyle: const TextStyle(fontSize: 16),
      ),
    );
    expect(find.text('One'), findsOneWidget);
    expect(find.text('Two'), findsOneWidget);
  });
}
