import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/messages.dart';
import 'package:nazuna/ui/player/seek_bar.dart';

import '../ui_support.dart';

void main() {
  for (final (name, size) in const [
    ('desktop', Size(1180, 760)),
    ('phone', Size(412, 892)),
    ('phone held sideways', Size(892, 412)),
  ]) {
    testApp('a message leaves the seek bar free on a $name', (tester) async {
      await start(tester, size);
      final shell = shellOf(tester);

      Future<void> check(String where) async {
        showMessage(shell.context, 'Could not play');
        await settle(tester);
        final message = tester.getRect(
          find
              .descendant(
                of: find.byType(SnackBar),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(message.bottom, lessThanOrEqualTo(size.height));
        for (final control in [
          find.byType(SeekBar),
          find.byTooltip('Pause'),
          find.byTooltip('Play'),
        ]) {
          for (final found in control.hitTestable().evaluate()) {
            final box = found.renderObject! as RenderBox;
            final rect = box.localToGlobal(Offset.zero) & box.size;
            expect(message.overlaps(rect), isFalse, reason: '$where: $rect');
          }
        }
      }

      await check('closed');
      shell.sheet.expand();
      for (final page in PlayerPage.values) {
        shell.sheet.page = page;
        await settle(tester);
        await check(page.name);
      }
    });
  }

  testApp('a favorite that can not be saved is taken back with a word', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    final song = app.player.song!;
    await tester.runAsync(
      () => database.customStatement('PRAGMA query_only = ON'),
    );
    app.collections.toggleFavorite(song);
    expect(app.collections.isFavorite(song), isTrue);
    final message = find.textContaining("Couldn't save the change");
    await pumpUntil(tester, () => message.evaluate().isNotEmpty);
    expect(app.collections.isFavorite(song), isFalse);
  });

  testApp('a message moves with the player', (tester) async {
    await start(tester, const Size(412, 892));
    final shell = shellOf(tester);
    shell.sheet
      ..page = PlayerPage.cover
      ..expand();
    await settle(tester);
    showMessage(shell.context, 'Could not play');
    await tester.pump(const Duration(milliseconds: 500));
    final open = tester.getRect(find.text('Could not play'));
    shell.sheet.collapse();
    await tester.pump(const Duration(seconds: 1));
    final closed = tester.getRect(find.text('Could not play'));
    expect(closed.bottom, lessThan(open.bottom - 64));
  });
}
