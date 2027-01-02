import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/equalizer_bars.dart';
import 'package:nazuna/ui/frozen.dart';

void main() {
  /// Whether the bars in [child] are drawn again while time passes.
  Future<bool> move(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(MaterialApp(home: child));
    final painter = tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(EqualizerBars),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    var moved = false;
    void move() => moved = true;
    painter.addListener(move);
    await tester.pump(const Duration(seconds: 1));
    painter.removeListener(move);
    return moved;
  }

  testWidgets('move while music plays', (tester) async {
    expect(await move(tester, const EqualizerBars(playing: true)), isTrue);
  });

  for (final (reason, child) in const [
    ('the music is paused', EqualizerBars(playing: false)),
    (
      'they are out of view',
      TickerMode(enabled: false, child: EqualizerBars(playing: true)),
    ),
    (
      'the player opens over them',
      Still(still: true, child: EqualizerBars(playing: true)),
    ),
    (
      'motion is reduced',
      MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: EqualizerBars(playing: true),
      ),
    ),
  ]) {
    testWidgets('keep still while $reason', (tester) async {
      expect(await move(tester, child), isFalse);
    });
  }
}
