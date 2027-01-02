import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/ui/player/seek_bar.dart';

import '../../support/app_tester.dart';
import '../../support/songs.dart';

void main() {
  final bar = find.byType(SeekBar);

  testApp('a tap seeks there', (tester, app) async {
    await app.showPart(SeekBar.new);
    await app.tap(bar);
    expect(app.player.position, app.player.duration * 0.5);
  });

  testApp('a long press seeks only once it is over', (tester, app) async {
    await app.showPart(SeekBar.new);
    final finger = await tester.startGesture(tester.getCenter(bar));
    await tester.pump(const Duration(milliseconds: 600));
    expect(app.player.position, Duration.zero);
    await finger.up();
    await tester.pumpAndSettle();
    expect(app.player.position, app.player.duration * 0.5);
  });

  testApp('a drag shows the time it would seek to', (tester, app) async {
    await app.showPart(SeekBar.new);
    final finger = await tester.startGesture(tester.getCenter(bar));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('1:30'), findsOneWidget);
    expect(app.player.position, Duration.zero);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testApp('a song of unknown length stays where it is', (tester, app) async {
    await app.showPart(SeekBar.new);
    await app.play([song('endless', duration: Duration.zero)]);
    await app.player.pause();
    await app.player.seek(const Duration(seconds: 7));
    await tester.pump();
    await app.tap(bar);
    expect(app.player.position, const Duration(seconds: 7));
  });

  testApp('the times beside the bar have room for a longer song', (
    tester,
    app,
  ) async {
    await app.showPart(() => const SeekBar(inlineTimes: true));
    double room() =>
        tester.getTopRight(find.text('0:00')).dx - tester.getTopLeft(bar).dx;
    final before = room();
    await app.play([song('long', duration: const Duration(hours: 1))]);
    await app.player.pause();
    await tester.pumpAndSettle();
    expect(find.text('1:00:00'), findsOneWidget);
    expect(room(), greaterThan(before));
  });
}
