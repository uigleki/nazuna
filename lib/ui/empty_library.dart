import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../library/library.dart';
import '../platform/platform.dart';
import 'empty_state.dart';
import 'l10n.dart';

/// Says why there are no songs, and what to do about it.
class EmptyLibrary extends StatelessWidget {
  const EmptyLibrary({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.read<Library>();
    final platform = context.read<AppPlatform>();
    final l10n = context.l10n;
    if (library.error is NoPermission && platform is AndroidPlatform) {
      return EmptyState(
        icon: Icons.library_music_rounded,
        title: l10n.permissionTitle,
        text: l10n.permissionText,
        action: FilledButton(
          onPressed: platform.askPermission,
          child: Text(l10n.allowAccess),
        ),
      );
    }
    if (platform is DesktopPlatform) {
      return EmptyState(
        icon: Icons.library_music_rounded,
        title: l10n.noMusicYet,
        text: l10n.noMusicInFolders(platform.folders.join(', ')),
        action: FilledButton(
          onPressed: () async {
            final added = await platform.addFolder(l10n.addFolder);
            if (added) library.rescanSoon();
          },
          child: Text(l10n.addFolder),
        ),
      );
    }
    return EmptyState(
      icon: Icons.library_music_rounded,
      title: l10n.noMusicYet,
      text: l10n.noMusicOnDevice,
    );
  }
}
