import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../artwork/artwork.dart';
import '../data/updates.dart';
import 'l10n.dart';
import 'player/sheet_layout.dart';
import 'selection.dart';
import 'tokens.dart';

void showMessage(
  BuildContext context,
  String text, {
  (String label, VoidCallback run)? action,
}) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
        // Material 3's narrowest snack bar on the desktop.
        width: isDesktop(context) ? 344 : null,
        margin: isDesktop(context)
            ? null
            : EdgeInsets.fromLTRB(
                WindowClass.compact.margin,
                0,
                WindowClass.compact.margin,
                SheetLayout.inset(MediaQuery.sizeOf(context), 0) +
                    (SongSelection.picking.value ? selectionInset : 0) +
                    Space.s,
              ),
        persist: false,
        action: action == null
            ? null
            : SnackBarAction(
                label: action.$1,
                textColor: context
                    .read<ArtworkController>()
                    .colors
                    .scheme(Theme.of(context).brightness)
                    .inversePrimary,
                onPressed: action.$2,
              ),
      ),
    );
}

Future<void> openLatestRelease() =>
    launchUrl(Uri.parse('https://$sourcePage/releases/latest'));

void showUndo(BuildContext context, String text, VoidCallback undo) =>
    showMessage(context, text, action: (context.l10n.undo, undo));
