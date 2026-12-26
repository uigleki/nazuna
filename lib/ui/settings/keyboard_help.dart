import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../tokens.dart';
import 'settings_tiles.dart';

List<(String, String)> shortcutHelp(AppLocalizations l10n) => [
  ('Space', l10n.shortcutPlayPause),
  ('← →', l10n.shortcutSeek),
  ('Ctrl ← →', l10n.shortcutPreviousNext),
  ('Ctrl ↑ ↓', l10n.shortcutVolume),
  ('M', l10n.mute),
  ('S', l10n.shuffle),
  ('R', l10n.shortcutRepeat),
  ('F', l10n.shortcutFavorite),
  ('P', l10n.shortcutPlayer),
  ('L', l10n.lyrics),
  ('Q', l10n.queue),
  ('Ctrl F', l10n.search),
  ('Ctrl 1 – 6', l10n.shortcutSection),
  ('Esc', l10n.shortcutBack),
  ('Ctrl Q', l10n.quit),
];

/// The keys that do something.
class KeyboardHelp extends StatelessWidget {
  const KeyboardHelp({super.key});

  @override
  Widget build(BuildContext context) => SettingsList(
    children: [
      Padding(
        padding: const EdgeInsets.all(Space.l),
        child: Table(
          columnWidths: const {0: IntrinsicColumnWidth()},
          children: [
            for (final (keys, action) in shortcutHelp(context.l10n))
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      end: Space.xl,
                      bottom: Space.m,
                    ),
                    child: Text(keys, style: context.text.labelLarge),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.m),
                    child: Text(action, style: context.text.bodyLarge),
                  ),
                ],
              ),
          ],
        ),
      ),
    ],
  );
}
