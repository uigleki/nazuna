import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/colors.dart';
import 'package:nazuna/ui/jump_bar.dart';

void main() {
  late ScrollController scroll;
  setUp(() => scroll = ScrollController());
  tearDown(() => scroll.dispose());

  Future<void> show(
    WidgetTester tester, {
    int count = 500,
    double bottom = 0,
    Stopwatch Function() stopwatch = Stopwatch.new,
    required String Function(double) letter,
    IndexedWidgetBuilder? row,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: JumpBar(
          colors: () => CoverColors(Colors.purple),
          controller: scroll,
          bottom: bottom,
          stopwatch: stopwatch,
          letter: letter,
          child: ListView.builder(
            controller: scroll,
            padding: EdgeInsets.only(bottom: bottom),
            itemExtent: 60,
            itemCount: count,
            itemBuilder: row ?? (_, i) => Text('row $i'),
          ),
        ),
      ),
    ),
  );

  /// The thumb only shows once the list has moved.
  Future<void> showThumb(WidgetTester tester) async {
    scroll.jumpTo(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  for (final (how, leave) in <(String, Future<void> Function(TestGesture))>[
    ('is lifted', (finger) => finger.up()),
    ('is taken away', (finger) => finger.cancel()),
  ]) {
    testWidgets('the thumb shows the letter until the finger $how', (
      tester,
    ) async {
      await show(tester, letter: (f) => f < 0.5 ? 'first' : 'second');
      await showThumb(tester);
      final finger = await tester.startGesture(const Offset(795, 20));
      await finger.moveBy(const Offset(0, 20));
      await tester.pump();
      expect(find.text('first'), findsOneWidget);
      await finger.moveBy(const Offset(0, 600));
      await tester.pump();
      expect(find.text('second'), findsOneWidget);
      await leave(finger);
      await tester.pumpAndSettle();
      expect(find.text('second'), findsNothing);
    });
  }

  testWidgets('the thumb at its end shows the end of the list', (tester) async {
    await show(tester, bottom: 100, letter: (_) => '');
    await showThumb(tester);
    final finger = await tester.startGesture(const Offset(795, 20));
    await finger.moveBy(const Offset(0, 620));
    await tester.pump();
    expect(scroll.offset, scroll.position.maxScrollExtent);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('the letter is that of the row at the top of the view', (
    tester,
  ) async {
    await show(
      tester,
      count: 100,
      bottom: 100,
      letter: (f) => 'letter ${(f * 100).floor()}',
    );
    await showThumb(tester);
    final finger = await tester.startGesture(const Offset(795, 5));
    await tester.pump();
    await finger.moveBy(const Offset(0, 600));
    await tester.pump();
    final top = tester.getTopLeft(find.text('row 91'));
    expect(top.dy, lessThanOrEqualTo(0));
    expect(top.dy, greaterThan(-60));
    expect(find.text('letter 91'), findsOneWidget);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('rows that race past the thumb do not load their images', (
    tester,
  ) async {
    late BuildContext row;
    await show(
      tester,
      stopwatch: clock.stopwatch,
      letter: (_) => '',
      row: (context, _) {
        row = context;
        return const SizedBox();
      },
    );
    bool deferred() => Scrollable.recommendDeferredLoadingForContext(row);
    await showThumb(tester);
    expect(deferred(), isFalse);
    final finger = await tester.startGesture(const Offset(795, 20));
    await finger.moveBy(const Offset(0, 100));
    expect(deferred(), isTrue);
    await tester.pump(const Duration(milliseconds: 150));
    expect(deferred(), isFalse, reason: 'the finger rests');
    await finger.moveBy(const Offset(30, 0));
    await finger.moveBy(const Offset(0, 2));
    expect(deferred(), isFalse, reason: 'the same rows stay in view');
    await finger.moveBy(const Offset(0, 100));
    expect(deferred(), isTrue);
    await finger.up();
    expect(deferred(), isFalse);
    await tester.pumpAndSettle();
  });

  testWidgets('the list may shrink to one screen during a drag', (
    tester,
  ) async {
    Future<void> list(int count) =>
        show(tester, count: count, letter: (f) => '${(f * count).floor()}');
    await list(500);
    await showThumb(tester);
    final finger = await tester.startGesture(const Offset(795, 20));
    await finger.moveBy(const Offset(0, 50));
    await tester.pump();
    await list(2);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await finger.up();
    await tester.pumpAndSettle();
  });
}
