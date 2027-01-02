import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/song_row.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  final songs = [
    song('One', artist: 'Ann', album: 'First'),
    song('Two', artist: 'Bob', album: 'Second'),
  ];

  testApp('a search narrows the songs to those that match', (
    tester,
    app,
  ) async {
    await app.start(phone, songs: songs);
    await tester.enterText(find.byType(TextField), 'bob');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(SongRow, 'Two'), findsOneWidget);
    expect(find.widgetWithText(SongRow, 'One'), findsNothing);
  });

  testApp('a search narrows the section it is made in', (tester, app) async {
    await app.start(phone, songs: songs);
    await app.openTab('Albums');
    await tester.enterText(find.byType(TextField), 'sec');
    await tester.pumpAndSettle();
    expect(find.text('Second').hitTestable(), findsOneWidget);
    expect(find.text('First').hitTestable(), findsNothing);
  });

  testApp('a tab further away slides in already searched', (tester, app) async {
    await app.start(phone, songs: songs);
    await app.openTab('Albums');
    await app.openTab('Songs');
    await tester.enterText(find.byType(TextField), 'bob');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Albums'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Second'), findsOneWidget);
    expect(find.text('First'), findsNothing);
    await tester.pumpAndSettle();
  });

  testApp('hiding the keyboard leaves the search field', (tester, app) async {
    await app.start(phone, songs: songs);
    await tester.showKeyboard(find.byType(TextField));
    bool focused() => tester
        .widget<EditableText>(find.byType(EditableText))
        .focusNode
        .hasFocus;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    expect(focused(), isTrue);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    expect(focused(), isFalse);
  });

  testApp('a mouse drags from one section to the next', (tester, app) async {
    await app.start(phone, songs: songs);
    await tester.drag(
      find.byType(TabBarView),
      const Offset(-300, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.byType(SongRow).hitTestable(), findsNothing);
    expect(find.text('Bob').hitTestable(), findsOneWidget);
  });

  group('the place in a list', () {
    final many = [for (var i = 10; i < 50; i++) song('Song $i', artist: 'Ann')];
    final last = find.widgetWithText(SongRow, 'Song 49');

    Future<void> go(AppTester app, String section) => app.tap(
      find.descendant(
        of: find.byType(NavigationDrawer),
        matching: find.text(section),
      ),
    );

    Future<void> scrollToEnd(WidgetTester tester) async {
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, -2000),
        9000,
      );
      await tester.pumpAndSettle();
      expect(last, findsOneWidget);
    }

    testApp('is kept while another section shows', (tester, app) async {
      await app.start(desktop, songs: many);
      await scrollToEnd(tester);
      await go(app, 'Artists');
      await go(app, 'Songs');
      expect(last, findsOneWidget);
    });

    testApp('is that of a search while there is one', (tester, app) async {
      await app.start(desktop, songs: many);
      await scrollToEnd(tester);
      await tester.enterText(find.byType(TextField), 'song');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(SongRow, 'Song 10'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(last, findsOneWidget);
    });
  });
}
