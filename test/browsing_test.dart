import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/tokens.dart';
import 'package:nazuna/library/song.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/ui/app_scope.dart';
import 'package:nazuna/ui/covers.dart';
import 'package:nazuna/ui/settings_page.dart';
import 'package:nazuna/ui/home.dart';
import 'package:nazuna/ui/selection.dart';
import 'package:nazuna/ui/song_actions.dart';
import 'package:nazuna/ui/song_list.dart';

import 'ui_support.dart';

void main() {
  for (final (name, size) in const [
    ('phone', Size(412, 892)),
    ('desktop', Size(1920, 1080)),
  ]) {
    testWidgets('search narrows the open section on a $name', (tester) async {
      await start(tester, size);
      await tester.ensureVisible(find.text('Albums'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Albums').hitTestable());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      final album = find.text('Album').hitTestable();
      expect(album, findsOneWidget);
      await tester.enterText(find.byType(TextField), 'nothing like it');
      await tester.pump(const Duration(seconds: 1));
      expect(album, findsNothing);
      expect(find.byType(SongRow).hitTestable(), findsNothing);
      await tester.enterText(find.byType(TextField), 'albu');
      await tester.pump(const Duration(seconds: 1));
      expect(album, findsOneWidget);
      await stop(tester);
    });
  }

  testWidgets('a section stays where it was scrolled to', (tester) async {
    await start(tester, const Size(1180, 760), copies: 20);
    double offset() => tester
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!
        .offset;
    Future<void> go(String section) async {
      await tester.tap(
        find.descendant(of: find.byType(Sidebar), matching: find.text(section)),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pump(const Duration(seconds: 1));
    final scrolled = offset();
    expect(scrolled, greaterThan(0));
    await go('Artists');
    expect(offset(), 0);
    await go('Songs');
    expect(offset(), scrolled);

    // What a search finds starts at the top, and leaves the place alone
    await go('Artists');
    await tester.enterText(find.byType(TextField), 'a');
    await tester.pump(const Duration(seconds: 1));
    await go('Songs');
    expect(offset(), 0);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump(const Duration(seconds: 1));
    expect(offset(), scrolled);
    await stop(tester);
  });

  testWidgets('a tab further away slides in already searched', (tester) async {
    await start(tester, const Size(412, 892));
    Future<void> go(String tab) async {
      await tester.ensureVisible(find.text(tab));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(tab).hitTestable());
      await tester.pump();
    }

    await go('Albums');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Album'), findsWidgets);
    await go('Songs');
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'nothing like it');
    await tester.pump(const Duration(seconds: 1));
    await go('Albums');
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Album'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await stop(tester);
  });

  testWidgets('a long press while picking extends to the song', (tester) async {
    await start(tester, const Size(412, 892));
    final rows = find.byType(SongRow);
    for (final row in [rows.first, rows.at(1), rows.first]) {
      await tester.longPress(row);
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('2 selected'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a long press does not pick a song let go of again', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    final rows = find.byType(SongRow);
    await tester.longPress(rows.first);
    await tester.pump(const Duration(seconds: 1));
    for (final row in [rows.at(1), rows.first]) {
      await tester.tap(row);
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.longPress(rows.at(1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1 selected'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('the last song can be scrolled clear of the selection bar', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), copies: 20);
    await tester.longPress(find.byType(SongRow).first);
    await settle(tester);
    await tester.fling(find.byType(SongRow).at(3), const Offset(0, -600), 5000);
    await settle(tester);
    await settle(tester);
    expect(
      tester.getRect(find.byType(SongRow).last).bottom,
      lessThanOrEqualTo(tester.getRect(find.text('1 selected')).top),
    );
    await stop(tester);
  });

  testWidgets('a picked song is let go of on another page', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.longPress(find.byType(SongRow).first);
    await tester.pump(const Duration(seconds: 1));
    expect(SongSelection.picking.value, isTrue);
    await tester.tap(find.text('Artists').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(SongSelection.picking.value, isFalse);
    final search = tester.widget<IgnorePointer>(
      find
          .ancestor(
            of: find.byType(SearchField),
            matching: find.byType(IgnorePointer),
          )
          .first,
    );
    expect(search.ignoring, isFalse);
    await stop(tester);
  });

  testWidgets('searching a page lets go of the songs picked in it', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    await tester.ensureVisible(find.text('Albums'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Albums').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Album').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.longPress(find.byType(SongRow).first);
    await tester.pump(const Duration(seconds: 1));
    expect(SongSelection.picking.value, isTrue);
    await tester.tap(find.byIcon(Icons.search_rounded).last);
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField).last, 'nothing like it');
    await tester.pump(const Duration(seconds: 1));
    expect(SongSelection.picking.value, isFalse);
    await stop(tester);
  });

  testWidgets('hiding the keyboard leaves the search field', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.showKeyboard(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 800);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'search');
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('search'));
    await stop(tester);
  });

  testWidgets('a mouse drags the pages of a narrow window', (tester) async {
    await start(tester, const Size(412, 892));
    await tester.tap(find.text('Artists').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(pages.page, 1);
    await tester.dragFrom(
      const Offset(100, 400),
      const Offset(300, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(pages.page, 0);
    await stop(tester);
  });

  testWidgets('every section but the playlists can be sorted and laid out', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    final home = tester.widget<HomePage>(find.byType(HomePage)).home;
    for (final section in Section.values) {
      home.section.value = section;
      await settle(tester);
      expect(
        find.byTooltip('Sort and layout'),
        section == Section.playlists ? findsNothing : findsOneWidget,
        reason: section.name,
      );
    }

    home.section.value = Section.genres;
    await settle(tester);
    await tester.tap(find.byTooltip('Sort and layout'));
    await settle(tester);
    await tester.tap(find.text('Number of songs'));
    await settle(tester);
    expect(app.settings.groupSort(Section.genres), GroupSort.songs);
    expect(app.settings.groupSort(Section.artists), GroupSort.name);
    final again = Settings();
    var loaded = false;
    unawaited(
      app.settings.settled.then((_) => again.load()).then((_) => loaded = true),
    );
    await pumpUntil(tester, () => loaded);
    expect(again.groupSort(Section.genres), GroupSort.songs);
    expect(again.groupSort(Section.folders), GroupSort.name);
    await stop(tester);
  });

  testWidgets('the sort menu switches a section to a grid', (tester) async {
    await start(tester, const Size(412, 892));
    app.settings.language = 'en';
    await tester.pump();
    expect(find.byType(CoverGrid), findsNothing);
    await tester.tap(find.byTooltip('Sort and layout'));
    await frames(tester, 80);
    await tester.tap(find.text('Artist'));
    await frames(tester, 40);
    expect(app.settings.sort, SongSort.artist);
    await tester.tap(find.text('Title'));
    await tester.tap(find.text('Grid'));
    await frames(tester, 40);
    expect(app.settings.sort, SongSort.title);
    await tester.tapAt(const Offset(200, 20));
    await frames(tester, 80);
    expect(find.byType(CoverGrid), findsOneWidget);
    expect(app.settings.isGrid(Section.songs), isTrue);
    expect(app.settings.isGrid(Section.albums), isFalse);
    await tester.tap(find.byType(CoverTile).last);
    await tester.pump();
    expect(app.player.song, app.library.songs.last);
    await tester.tap(
      find.descendant(
        of: find.byType(CoverTile).first,
        matching: find.byType(SongMenuButton),
      ),
    );
    await frames(tester, 80);
    expect(find.text('Song info'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await frames(tester, 80);
    await tester.longPress(find.byType(CoverTile).first);
    await frames(tester, 40);
    expect(find.text('1 selected'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await stop(tester);
  });

  testWidgets('scrolling the settings leaves their sliders alone', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    app.settings
      ..language = 'en'
      ..shortest = 0;
    await tester.pump();
    await tester.tap(find.byIcon(Icons.settings_rounded));
    await frames(tester, 80);
    await tester.tap(find.text('Library'));
    await frames(tester, 80);
    final slider = find.byType(Slider);
    final finger = await tester.startGesture(
      tester.getCenter(slider) + const Offset(80, 0),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await finger.moveBy(const Offset(0, -40));
    await finger.moveBy(const Offset(0, -40));
    await finger.up();
    await frames(tester, 20);
    expect(app.settings.shortest, 0);
    await tester.drag(slider, const Offset(100, 0));
    await frames(tester, 20);
    expect(app.settings.shortest, greaterThan(0));
    await stop(tester);
  });

  testWidgets('a window of medium width has a rail', (tester) async {
    await start(tester, const Size(700, 900));
    expect(find.byType(TabBar), findsNothing);
    final rail = find.byType(NavigationRail);
    int? selected() => tester.widget<NavigationRail>(rail).selectedIndex;
    expect(selected(), 0);
    await tester.tap(
      find.descendant(of: rail, matching: find.byTooltip('Settings')),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.tap(find.descendant(of: rail, matching: find.text('Albums')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SettingsPage), findsNothing);
    expect(selected(), 2);
    // Turned, the same window keeps its section
    tester.view.physicalSize = const Size(412, 892);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NavigationRail), findsNothing);
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 2);
    await stop(tester);
  });

  testWidgets('covers around what a list shows are in memory before it does', (
    tester,
  ) async {
    await start(tester, const Size(412, 892));
    final context = tester.element(find.byType(HomePage));
    final songs = [
      for (final song in app.library.songs)
        if (song.hasCover) song,
    ];
    ImageProvider cover(Song song) =>
        app.covers.sized(context, song, Sizes.listImage);
    await pumpUntil(tester, () => imageCache.containsKey(cover(songs.last)));
    await settle(tester);
    imageCache
      ..clear()
      ..clearLiveImages();
    app.covers.readAround(context, songs, 0, (song) => song);
    await pumpUntil(
      tester,
      () =>
          songs.every((song) => imageCache.statusForKey(cover(song)).keepAlive),
    );
    await stop(tester);
  });

  testWidgets('a song that is gone takes no cover from others in a list', (
    tester,
  ) async {
    await start(tester, const Size(412, 892), copies: 2);
    final [gone, there, ...] = [
      for (final song in app.library.songs)
        if (song.path.endsWith('.mp3')) song,
    ];
    expect(there.cover, gone.cover);
    await tester.runAsync(() => File(gone.path).delete());
    await tester.pumpWidget(
      AppScope(
        app: app,
        child: MaterialApp(
          home: Column(
            children: [
              // Larger than the thumbnails, so read from the files
              for (final song in [gone, there]) CoverBox(song, size: 200),
            ],
          ),
        ),
      ),
    );
    Finder within(int i, Type type) => find.descendant(
      of: find.byType(CoverBox).at(i),
      matching: find.byType(type),
    );
    await pumpUntil(
      tester,
      () =>
          within(0, Icon).evaluate().isNotEmpty &&
          tester
              .widgetList<RawImage>(within(1, RawImage))
              .any((i) => i.image != null),
    );
    await stop(tester);
  });
}
