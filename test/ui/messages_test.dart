import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/messages.dart';
import 'package:nazuna/ui/player/seek_bar.dart';
import 'package:nazuna/ui/shell.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  void show(WidgetTester tester) =>
      showMessage(tester.element(find.byType(Shell)), 'Could not play');

  final text = find.text('Could not play');

  for (final (name, size) in const [
    ('desktop', desktop),
    ('phone', phone),
    ('phone held sideways', Size(892, 412)),
  ]) {
    Future<void> expectFree(WidgetTester tester) async {
      show(tester);
      await tester.pumpAndSettle();
      final message = tester.getRect(
        find.ancestor(of: text, matching: find.byType(Material)).first,
      );
      expect(message.bottom, lessThanOrEqualTo(size.height));
      for (final control in [find.byType(SeekBar), find.byTooltip('Play')]) {
        for (final shown in control.hitTestable().evaluate()) {
          final box = shown.renderObject! as RenderBox;
          final rect = box.localToGlobal(Offset.zero) & box.size;
          expect(message.overlaps(rect), isFalse, reason: '$rect');
        }
      }
    }

    testApp('a message on a $name leaves the closed player free', (
      tester,
      app,
    ) async {
      await app.start(size, songs: [song('One')]);
      await expectFree(tester);
    });

    for (final page in PlayerPage.values) {
      testApp('a message on a $name leaves the ${page.name} free', (
        tester,
        app,
      ) async {
        await app.start(size, songs: [song('One')]);
        app.settings.playerPage = page;
        await app.openPlayer();
        await expectFree(tester);
      });
    }
  }

  testApp('a message moves with the player', (tester, app) async {
    await app.start(phone, songs: [song('One')]);
    await app.openPlayer();
    show(tester);
    await tester.pumpAndSettle();
    final open = tester.getRect(text);
    await app.closePlayer();
    expect(tester.getRect(text).bottom, lessThan(open.bottom - 64));
  });

  testApp('a favorite that can not be saved is taken back with a word', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: [song('One')]);
    await app.refuseWrites();
    app.collections.toggleFavorite(app.player.song!);
    final message = find.textContaining("Couldn't save the change");
    await app.pumpUntil(() => message.evaluate().isNotEmpty);
    expect(app.collections.favorites, isEmpty);
  });
}
