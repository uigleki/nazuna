import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/drag_handle.dart';

import '../../support/app_tester.dart';
import '../../support/songs.dart';

void main() {
  Future<void> start(AppTester app) async {
    await app.start(
      phone,
      songs: [
        for (final name in ['A', 'B', 'C']) song(name),
      ],
    );
    app.settings.playerPage = PlayerPage.queue;
    await app.openPlayer();
  }

  List<String> titles(AppTester app) => [
    for (final entry in app.player.queue.items) entry.song.title,
  ];

  testApp('a tap plays the song', (tester, app) async {
    await start(app);
    await app.tap(find.text('B'));
    expect(app.player.song!.title, 'B');
    expect(find.text('1 song left'), findsOneWidget);
  });

  testApp('a song can be taken out, which can be undone', (tester, app) async {
    await start(app);
    await app.tap(find.byTooltip('Remove').last);
    expect(titles(app), ['A', 'B']);
    await app.tap(find.text('Undo'));
    expect(titles(app), ['A', 'B', 'C']);
  });

  testApp('the handle moves a song', (tester, app) async {
    await start(app);
    await tester.dragHandle(const [Offset(0, 110)]);
    expect(titles(app), isNot(['A', 'B', 'C']));
    expect(titles(app), unorderedEquals(['A', 'B', 'C']));
  });

  testApp('a swipe from the handle turns the page', (tester, app) async {
    await start(app);
    await tester.dragHandle(const [Offset(-250, 20)]);
    expect(titles(app), ['A', 'B', 'C']);
    expect(app.settings.playerPage, PlayerPage.cover);
  });

  testApp('a tap on the handle leaves the song playing', (tester, app) async {
    await start(app);
    await app.tap(find.byType(DragHandle).last);
    expect(app.player.song!.title, 'A');
  });
}
