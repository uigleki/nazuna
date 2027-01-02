import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nazuna/ui/cover_box.dart';

import '../support/app_tester.dart';

void main() {
  testApp('a song that is gone takes no cover from others of its album', (
    tester,
    app,
  ) async {
    await app.startWithFiles(['song.mp3', 'song.mp3']);
    final [gone, there] = app.library.songs;
    expect(there.cover, gone.cover);
    await tester.runAsync(() => File(gone.path).delete());
    await app.showPart(
      () => Column(
        children: [
          // Larger than the thumbnails, so read from the files
          for (final song in [gone, there]) CoverBox(song, size: 200),
        ],
      ),
    );
    Finder within(int i, Type type) => find.descendant(
      of: find.byType(CoverBox).at(i),
      matching: find.byType(type),
    );
    await app.pumpUntil(
      () =>
          within(0, Icon).evaluate().isNotEmpty &&
          tester
              .widgetList<RawImage>(within(1, RawImage))
              .any((i) => i.image != null),
    );
  });
}
