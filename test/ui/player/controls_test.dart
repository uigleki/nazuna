import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide RepeatMode;
import 'package:nazuna/model/repeat_mode.dart';
import 'package:nazuna/ui/player/controls.dart';

import '../../support/app_tester.dart';

void main() {
  group('the volume', () {
    testApp('follows the wheel over its bar', (tester, app) async {
      await app.showPart(VolumeControl.new);
      app.player.setVolume(0.5);
      await tester.pump();
      final mouse = TestPointer(1, PointerDeviceKind.mouse)
        ..hover(tester.getCenter(find.byType(Slider)));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 100)));
      expect(app.player.volume, closeTo(0.4, 1e-9));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
      expect(app.player.volume, closeTo(0.6, 1e-9));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 2000)));
      expect(app.player.volume, 0);
    });

    testApp('has a slider that unfolds for the mouse', (tester, app) async {
      await app.showPart(() => const VolumeControl(folds: true));
      final slider = find.byType(Slider).hitTestable();
      expect(slider, findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(IconButton)));
      await tester.pumpAndSettle();
      expect(slider, findsOneWidget);
    });

    testApp('is muted and comes back by its button', (tester, app) async {
      await app.showPart(VolumeControl.new);
      app.player.setVolume(0.5);
      await tester.pump();
      await app.tap(find.byTooltip('Mute'));
      expect(app.player.volume, 0);
      await app.tap(find.byTooltip('Unmute'));
      expect(app.player.volume, 0.5);
    });
  });

  testApp('shuffle says whether it is on', (tester, app) async {
    await app.showPart(ShuffleButton.new);
    final off = find.byTooltip('Shuffle is off');
    expect(tester.getSemantics(off), isSemantics(isSelected: false));
    await app.tap(off);
    expect(app.player.queue.shuffle, isTrue);
    expect(
      tester.getSemantics(find.byTooltip('Shuffle is on')),
      isSemantics(isSelected: true),
    );
  });

  testApp('repeat goes from off to all, one, and off', (tester, app) async {
    await app.showPart(RepeatButton.new);
    for (final (label, selected, next) in const [
      ('Repeat is off', false, RepeatMode.all),
      ('Repeating all', true, RepeatMode.one),
      ('Repeating this song', true, RepeatMode.off),
    ]) {
      final button = find.byTooltip(label);
      expect(tester.getSemantics(button), isSemantics(isSelected: selected));
      await app.tap(button);
      expect(app.player.queue.repeat, next);
    }
  });

  testApp('the heart keeps the song, and lets go of it', (tester, app) async {
    await app.showPart(() => FavoriteButton(song: app.player.song!));
    await app.tap(find.byTooltip('Add to favorites'));
    expect(app.collections.favorites, [app.player.song!.id]);
    await app.tap(find.byTooltip('Remove from favorites'));
    expect(app.collections.favorites, isEmpty);
  });
}
