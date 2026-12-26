import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/artwork/colors.dart';
import 'package:nazuna/ui/jump_bar.dart';

void main() {
  testWidgets('dragging the thumb shows the letter until the finger leaves', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JumpBar(
            colors: () => CoverColors(Colors.purple),
            controller: scroll,
            bottom: 100,
            letter: (f) => f < 0.5 ? 'first' : 'second',
            child: ListView.builder(
              controller: scroll,
              itemExtent: 60,
              itemCount: 500,
              itemBuilder: (context, i) => Text('row $i'),
            ),
          ),
        ),
      ),
    );
    for (final cancel in [false, true]) {
      scroll.jumpTo(0);
      scroll.jumpTo(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final finger = await tester.startGesture(const Offset(795, 20));
      await tester.pump();
      await finger.moveBy(const Offset(0, 20));
      await tester.pump();
      expect(find.text('first'), findsOneWidget);
      await finger.moveBy(const Offset(0, 600));
      await tester.pump();
      expect(find.text('second'), findsOneWidget);
      expect(scroll.offset, scroll.position.maxScrollExtent);
      cancel ? await finger.cancel() : await finger.up();
      await tester.pump();
      expect(find.text('second'), findsNothing);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the letter is that of the row at the top of the view', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JumpBar(
            colors: () => CoverColors(Colors.purple),
            controller: scroll,
            bottom: 100,
            letter: (f) => 'letter ${(f * 100).floor()}',
            child: ListView.builder(
              controller: scroll,
              padding: const EdgeInsets.only(bottom: 100),
              itemExtent: 60,
              itemCount: 100,
              itemBuilder: (context, i) => Text('row $i'),
            ),
          ),
        ),
      ),
    );
    scroll.jumpTo(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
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
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    late BuildContext row;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JumpBar(
            colors: () => CoverColors(Colors.purple),
            controller: scroll,
            bottom: 0,
            stopwatch: clock.stopwatch,
            letter: (_) => '',
            child: ListView.builder(
              controller: scroll,
              itemExtent: 60,
              itemCount: 500,
              itemBuilder: (context, i) {
                row = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    bool deferred() => Scrollable.recommendDeferredLoadingForContext(row);
    scroll.jumpTo(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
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
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    Widget list(int count) => MaterialApp(
      home: Scaffold(
        body: JumpBar(
          colors: () => CoverColors(Colors.purple),
          controller: scroll,
          bottom: 0,
          letter: (f) => '${(f * count).floor()}',
          child: ListView.builder(
            controller: scroll,
            itemExtent: 60,
            itemCount: count,
            itemBuilder: (context, i) => const SizedBox(),
          ),
        ),
      ),
    );
    await tester.pumpWidget(list(500));
    scroll.jumpTo(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final finger = await tester.startGesture(const Offset(795, 20));
    await finger.moveBy(const Offset(0, 50));
    await tester.pump();
    await tester.pumpWidget(list(2));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await finger.up();
    await tester.pumpAndSettle();
  });
}
