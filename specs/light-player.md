# Light player

## Goal

In the light theme, the player sheet is light too.
Today it is dark in both themes: `playerTheme` in `lib/ui/theme.dart` always builds a dark theme, the backdrop shader (`shaders/backdrop.frag`) caps its brightness so white text stays readable, and the ink is the fixed near-white `onPlayer` / `onPlayerDim`.

## Decisions

- The player follows the app's brightness, which follows the system's.
  There is no separate setting.
- The light player keeps today's look: the slowly moving, blurred cover backdrop, which crossfades between songs.
  Its brightness is mapped into a light, soft range instead of the dark one, so that dark text and icons stay readable on any cover, including a very dark one.
  Do not replace it with a flat Material surface.
- The ink is dark in the light player.
  `onPlayer` and `onPlayerDim` stop being constants and follow the player's brightness, everywhere they are used: the sheet, the queue, the lyrics (including the glyph shader `shaders/lyric.frag`), the seek bar and the controls.
- The collapsed mini player is light too, since it is the same sheet.
- With no cover, the light player uses a light fallback, matching the dark one's `0xFF26242A`.
- The cover-colored theme seed still tints the player's Material widgets (sliders, menus, chips), now in its light scheme.
- `pureBlack` keeps affecting the dark theme only.

## Out of scope

- The Android floating lyrics window.
- Any other change to the dark player.

## Done

- `flutter analyze` is clean and `flutter test` passes.
- Using the `verify` skill on Linux, with the desktop in light and then dark mode: the open player, the mini player, the lyrics panel and the queue panel are light with dark ink in light mode, and unchanged in dark mode.
  Check with a very dark cover, a very bright cover, and a song with no cover; text is readable in each.
