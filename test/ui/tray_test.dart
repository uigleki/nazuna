import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/platform/platform.dart';
import 'package:nazuna/ui/tray.dart';

import '../support/app_tester.dart';
import '../support/songs.dart';

void main() {
  Future<void> start(AppTester app) async {
    await app.start(desktop, songs: [song('One'), song('Two')]);
    Tray(app.platform, app.player, app.library, app.settings).start();
  }

  List<String> labels(AppTester app) => [
    for (final item in app.platform.tray) item.label,
  ];

  testApp('offers to play while paused', (tester, app) async {
    await start(app);
    expect(labels(app), ['Show window', 'Play', 'Previous', 'Next', 'Quit']);
  });

  testApp('plays from its menu, and then offers to pause', (tester, app) async {
    await start(app);
    app.platform.onTray(TrayCommand.toggle);
    await tester.pump();
    expect(app.player.playing, isTrue);
    expect(labels(app)[1], 'Pause');
  });

  testApp('goes no further than the last song', (tester, app) async {
    await start(app);
    app.platform.onTray(TrayCommand.next);
    await tester.pump();
    expect(app.player.song!.title, 'Two');
    expect(app.platform.tray[3].enabled, isFalse);
  });

  testApp('follows the language', (tester, app) async {
    await start(app);
    app.settings.language = 'zh-Hant';
    expect(labels(app).first, '顯示視窗');
  });

  testApp('goes and comes back with its setting', (tester, app) async {
    await start(app);
    app.settings.trayIcon = false;
    expect(app.platform.tray, isEmpty);
    app.settings.trayIcon = true;
    expect(app.platform.tray, isNotEmpty);
  });
}
