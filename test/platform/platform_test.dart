import 'package:flutter_test/flutter_test.dart';
import 'package:nazuna/data/settings.dart';
import 'package:nazuna/platform/platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'choosing other folders asks for a scan, and other settings do not',
    () async {
      final settings = Settings();
      var changes = 0;
      DesktopPlatform(settings, '/music').changes.listen((_) => changes++);
      settings.language = 'en';
      await pumpEventQueue();
      expect(changes, 0);
      settings.setFolders(['/other']);
      await pumpEventQueue();
      expect(changes, 1);
      settings.setFolderIncluded('/other/voice', false);
      await pumpEventQueue();
      expect(changes, 2);
    },
  );
}
