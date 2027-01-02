import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/model/equalizer.dart';
import 'package:nazuna/ui/settings/equalizer_view.dart';
import 'package:nazuna/ui/settings/playback_settings.dart';

import '../../support/app_tester.dart';

void main() {
  testApp('ReplayGain has nothing to set while it is off', (tester, app) async {
    await app.showPart(PlaybackSettings.new);
    final preamp = find.descendant(
      of: find.widgetWithText(ListTile, 'Pre-amplification'),
      matching: find.byType(Slider),
    );
    expect(tester.getSemantics(preamp), isSemantics(isEnabled: false));
    await app.tap(find.text('Volume leveling'));
    await app.tap(find.text('By song'));
    expect(tester.getSemantics(preamp), isSemantics(isEnabled: true));
  });

  group('the equalizer', () {
    final sliders = find.byType(Slider);

    Future<void> show(AppTester app) =>
        app.showPart(() => const SingleChildScrollView(child: EqualizerView()));

    testApp('turns on with a preset', (tester, app) async {
      await show(app);
      await app.tap(find.text('Bass boost'));
      expect(
        app.settings.equalizer,
        Equalizer(on: true, gains: EqualizerPreset.bass.gains),
      );
      expect(app.engine.equalizer, EqualizerPreset.bass.gains);
    });

    testApp('can be heard while a band is dragged, and is kept after', (
      tester,
      app,
    ) async {
      await show(app);
      final finger = await tester.startGesture(tester.getCenter(sliders.first));
      await finger.moveBy(const Offset(0, -30));
      await finger.moveBy(const Offset(0, -30));
      await tester.pump();
      expect(app.engine.equalizer!.first, isPositive);
      expect(app.settings.equalizer.gains.first, 0);
      await finger.up();
      await tester.pumpAndSettle();
      expect(app.settings.equalizer.gains.first, isPositive);
      expect(find.widgetWithText(ChoiceChip, 'Custom'), findsOneWidget);
    });

    testApp('resets to flat, and stays on', (tester, app) async {
      await show(app);
      await app.tap(find.text('Rock'));
      await app.tap(find.text('Reset'));
      expect(app.settings.equalizer.preset, EqualizerPreset.flat);
      expect(app.settings.equalizer.on, isTrue);
    });
  });
}
