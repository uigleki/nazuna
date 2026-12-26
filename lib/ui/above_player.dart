import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../playback/player.dart';
import 'player/sheet_layout.dart';
import 'tokens.dart';

/// The space to leave free at the bottom of a page, which [AbovePlayer] gives.
double bottomInset(BuildContext context) =>
    MediaQuery.viewPaddingOf(context).bottom;

/// Counts the mini player, while there is one, among what covers the bottom of [child].
class AbovePlayer extends StatelessWidget {
  const AbovePlayer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.read<PlayerController>(),
    builder: (context, child) {
      final media = MediaQuery.of(context);
      final bottom = media.viewPadding.bottom;
      return MediaQuery(
        data: media.copyWith(
          viewPadding: media.viewPadding.copyWith(
            bottom: context.read<PlayerController>().song == null
                ? bottom + Space.s
                : SheetLayout.inset(media.size, bottom),
          ),
        ),
        child: child!,
      );
    },
    child: child,
  );
}
