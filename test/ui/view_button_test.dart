import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/cover_grid.dart';
import 'package:nazuna/ui/group_row.dart';
import 'package:nazuna/ui/song_row.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  final button = find.byTooltip('Sort and layout').hitTestable();

  /// The titles in the list that shows, from the top down.
  List<String> titles(WidgetTester tester) => [
    for (final row in tester.widgetList(
      find
          .byWidgetPredicate((w) => w is SongRow || w is GroupRow)
          .hitTestable(),
    ))
      switch (row) {
        SongRow(:final song) => song.title,
        GroupRow(:final title) => title,
        _ => throw StateError('$row'),
      },
  ];

  for (final section in [
    'Songs', 'Artists', 'Albums', 'Folders', 'Genres', //
  ]) {
    testApp('$section can be sorted and laid out', (tester, app) async {
      await app.start(
        phone,
        songs: [
          song('One', artist: 'Ann', album: 'First', genres: ['Pop']),
        ],
      );
      await app.openTab(section);
      expect(button, findsOneWidget);
    });
  }

  testApp('playlists stay in the order they were put in', (tester, app) async {
    await app.start(phone, songs: [song('One')]);
    await app.openTab('Playlists');
    expect(button, findsNothing);
  });

  testApp('sorts the songs by artist', (tester, app) async {
    await app.start(
      phone,
      songs: [
        song('One', artist: 'Bob'),
        song('Two', artist: 'Ann'),
      ],
    );
    expect(titles(tester), ['One', 'Two']);
    await app.tap(button);
    await app.tap(find.text('Artist'));
    await app.back();
    expect(titles(tester), ['Two', 'One']);
  });

  testApp('sorts each section of groups on its own', (tester, app) async {
    await app.start(
      phone,
      songs: [
        song('One', artist: 'Ann', genres: ['Jazz']),
        song('Two', artist: 'Bob', genres: ['Pop']),
        song('Three', artist: 'Bob', genres: ['Pop']),
      ],
    );
    await app.openTab('Genres');
    await app.tap(button);
    await app.tap(find.text('Number of songs'));
    await app.back();
    expect(titles(tester), ['Pop', 'Jazz']);
    await app.openTab('Artists');
    expect(titles(tester), ['Ann', 'Bob']);
  });

  testApp('lays a section out as a grid, and no other', (tester, app) async {
    await app.start(phone, songs: [song('One', album: 'First')]);
    await app.tap(button);
    await app.tap(find.text('Grid'));
    await app.back();
    expect(find.byType(CoverGrid), findsOneWidget);
    await app.openTab('Albums');
    expect(find.byType(CoverGrid).hitTestable(), findsNothing);
  });

  group('a song in the grid', () {
    Future<void> start(WidgetTester tester, AppTester app) async {
      await app.start(phone, songs: [song('One'), song('Two')]);
      app.settings.setGrid(Section.songs, true);
      await tester.pumpAndSettle();
    }

    final tile = find.widgetWithText(CoverTile, 'Two');

    testApp('plays when tapped', (tester, app) async {
      await start(tester, app);
      await app.tap(tile);
      expect(app.player.song!.title, 'Two');
    });

    testApp('has the menu of a song', (tester, app) async {
      await start(tester, app);
      await app.tap(
        find.descendant(of: tile, matching: find.byTooltip('More')),
      );
      expect(find.text('Song info'), findsOneWidget);
    });

    testApp('is picked by a long press', (tester, app) async {
      await start(tester, app);
      await app.longPress(tile);
      expect(find.text('1 selected'), findsOneWidget);
    });
  });
}
