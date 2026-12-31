import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/cover_grid.dart';

void main() {
  testWidgets('a scroll builds only the tiles that come into view', (
    tester,
  ) async {
    final built = <int>[];
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: CustomScrollView(
          controller: scroll,
          slivers: [
            CoverGrid(
              itemCount: 500,
              itemBuilder: (_, i, _) {
                built.add(i);
                return Text('$i');
              },
            ),
          ],
        ),
      ),
    );
    final first = {...built};
    built.clear();
    for (var i = 1; i <= 10; i++) {
      scroll.jumpTo(i * 40);
      await tester.pump();
    }
    expect(built, isNotEmpty);
    expect(built.toSet().intersection(first), isEmpty);
    expect(built.toSet(), hasLength(built.length));
  });
}
