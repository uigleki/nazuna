import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../artwork/artwork.dart';
import '../data/updates.dart';
import 'l10n.dart';
import 'player/sheet_controller.dart';
import 'player/sheet_layout.dart';
import 'selection.dart';

/// Keeps the messages of the [Scaffold] in [child] off the controls of the player, even as it opens and turns under them.
class MessagePlace extends StatelessWidget {
  const MessagePlace({super.key, required this.sheet, required this.child});

  final SheetController sheet;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([sheet, SongSelection.picking]),
      child: child,
      builder: (context, child) {
        final layout = SheetLayout(
          size: media.size,
          top: media.viewPadding.top,
          bottom: media.viewPadding.bottom,
          open: sheet.isOpen ? 1 : 0,
          page: sheet.page.place,
          textScaler: media.textScaler.clamp(
            maxScaleFactor: SheetLayout.largestText(media.size),
          ),
        );
        final picking = SongSelection.picking.value && !sheet.isOpen;
        return Theme(
          data: theme.copyWith(
            snackBarTheme: theme.snackBarTheme.copyWith(
              insetPadding:
                  layout.message +
                  EdgeInsets.only(bottom: picking ? selectionInset : 0),
            ),
          ),
          child: child!,
        );
      },
    );
  }
}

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
