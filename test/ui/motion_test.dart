import 'package:flutter/physics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/ui/motion.dart';

void main() {
  final spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 300,
    ratio: 0.9,
  );

  SpringValue springValue({double value = 0}) {
    final springValue = SpringValue(
      const TestVSync(),
      value: value,
      spring: spring,
    );
    addTearDown(springValue.dispose);
    return springValue;
  }

  /// Draws frames for as long as a spring takes to be on its way.
  Future<void> begin(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('comes to rest right at its target', (tester) async {
    final value = springValue()..to(1);
    await tester.pumpAndSettle();
    expect(value.value, 1);
    expect(value.isMoving, isFalse);
  });

  testWidgets('keeps its place and speed when sent back on its way', (
    tester,
  ) async {
    final value = springValue()..to(1);
    await begin(tester);
    final (place, speed) = (value.value, value.velocity);
    expect(speed, greaterThan(1));

    value.to(0);
    await tester.pump();
    expect(value.value, place);
    await tester.pump(const Duration(milliseconds: 1));
    expect(value.velocity, closeTo(speed, speed / 4));
    await tester.pumpAndSettle();
    expect(value.value, 0);
  });

  testWidgets('goes on at the speed it is let go of', (tester) async {
    final value = springValue()..to(1, velocity: 20);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(value.velocity, closeTo(20, 1));
    await tester.pumpAndSettle();
  });

  testWidgets('stays where it is held', (tester) async {
    final value = springValue()..to(1);
    await begin(tester);
    final held = value.value;
    value.hold();
    await tester.pump(const Duration(seconds: 1));
    expect(value.value, held);
  });

  testWidgets('never passes its target with reduced motion', (tester) async {
    final value = springValue();
    var furthest = 0.0;
    value
      ..addListener(() {
        if (value.value > furthest) furthest = value.value;
      })
      ..fadeTo(1);
    await tester.pumpAndSettle();
    expect(furthest, 1);
  });

  test('a surface pulled past its ends resists ever more', () {
    expect(rubber(0.5), 0.5);
    expect(rubber(1.1) - 1, inExclusiveRange(0, 0.1));
    expect(rubber(3) - rubber(2), lessThan(rubber(2) - rubber(1)));
    expect(rubber(-1), inExclusiveRange(-0.1, 0));
  });
}
