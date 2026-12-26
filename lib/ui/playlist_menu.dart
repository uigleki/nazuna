import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/collections.dart';
import '../library/library.dart';
import '../library/m3u.dart';
import '../platform/platform.dart';
import 'l10n.dart';
import 'menu.dart';
import 'messages.dart';
import 'panels.dart';

class PlaylistMenu extends StatelessWidget {
  const PlaylistMenu({super.key, required this.id, this.onDeleted});

  final int id;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final collections = context.read<Collections>();
    final l10n = context.l10n;
    return MenuButton(
      tooltip: l10n.playlistOptions,
      icon: Icons.more_vert_rounded,
      items: [
        MenuAction(Icons.edit_rounded, l10n.rename, () async {
          final name = collections.playlist(id)!.name;
          final next = await askName(
            context,
            title: l10n.renamePlaylist,
            initial: name,
          );
          if (next == null || next == name) return;
          final undo = collections.renamePlaylist(id, next);
          if (context.mounted) {
            showUndo(context, l10n.renamedTo(next), undo);
          }
        }),
        MenuAction(Icons.save_alt_rounded, l10n.exportPlaylist, () async {
          final library = context.read<Library>();
          final platform = context.read<AppPlatform>();
          final playlist = collections.playlist(id)!;
          final songs = [
            for (final (_, song) in resolveAll(library, playlist.songs)) song,
          ];
          final bool saved;
          try {
            saved = await platform.savePlaylist(
              context.l10n.exportPlaylistTitle,
              playlist.name,
              writeM3u(songs),
            );
          } on Exception catch (error) {
            if (context.mounted) {
              showMessage(context, l10n.exportFailed(reasonOf(error)));
            }
            return;
          }
          if (saved && context.mounted) {
            showMessage(context, l10n.exportedPlaylist(playlist.name));
          }
        }),
        MenuAction(Icons.delete_outline_rounded, l10n.delete, () {
          final name = collections.playlist(id)!.name;
          final undo = collections.deletePlaylist(id);
          showUndo(context, l10n.deletedPlaylist(name), undo);
          onDeleted?.call();
        }),
      ],
    );
  }
}
