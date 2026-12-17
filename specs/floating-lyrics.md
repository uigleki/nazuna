# Floating lyrics (Android)

## Goal

Show the lyrics of the playing song in a small window that floats over other apps, so the user can follow along without opening Nazuna, like the desktop lyrics in APlayer (rRemix).
Android only.

## Reference

APlayer is open source and is the model to follow, except where a decision below says otherwise:

- [`DesktopLyricView.kt`](https://github.com/rRemix/APlayer/blob/master/app/src/main/java/remix/myplayer/ui/widget/desktop/DesktopLyricView.kt): touch handling, locking, and the Android 12 pass-through fix.
- [`layout_desktop_lyric.xml`](https://github.com/rRemix/APlayer/blob/master/app/src/main/res/layout/layout_desktop_lyric.xml): the two lines and the control bar.
- [`DesktopLyricTextView.java`](https://github.com/rRemix/APlayer/blob/master/app/src/main/java/remix/myplayer/ui/widget/desktop/DesktopLyricTextView.java): scrolling a line too long to fit.
- [`MusicService.kt`](https://github.com/rRemix/APlayer/blob/master/app/src/main/java/remix/myplayer/service/MusicService.kt): when the window shows and hides (search for `isAppOnForeground` and `TYPE_APPLICATION_OVERLAY`).

## Decisions

### How it is built

- The window is a native Android view added with `WindowManager` as `TYPE_APPLICATION_OVERLAY`, not a Flutter view.
  It needs the "display over other apps" permission (`SYSTEM_ALERT_WINDOW`).
- Lyrics loading moves out of the player sheet.
  `LyricsController` (`lib/ui/lyrics_view.dart`) is created per `PlayerSheet` today; make one that lives as long as the app (`App` in `lib/ui/app_scope.dart`) and have both the sheet and the floating lyrics use it.
- The native side keeps time itself.
  Dart sends the whole lyrics when the song changes, and a position plus playing/paused state when playback starts, pauses, or seeks.
  The native view advances lines on its own clock, so lines change on time while Flutter draws no frames in the background.
- Everything the user sets (on, locked, position, size, color) is saved in `settings.json` with the other settings (`lib/data/settings.dart`) and survives a restart.

### What it shows

- Two lines, centered.
  The first is the current line.
  The second is its translation when the lyrics have one (`LyricLine.text` holds it after a `\n`), otherwise the next line, dimmed.
- Before the first line starts, show the first line as the current line.
- A current line too long to fit scrolls sideways across the time it is sung, as APlayer does; the second line is cut off with an ellipsis.
- No word-by-word (karaoke) highlighting.
- Lyrics without timestamps, or no lyrics at all: one line with "Title - Artist".
- Text has an outline or shadow so it is readable on any wallpaper or app.

### When it shows

It shows only when all of these are true:

- the user turned it on;
- a song is loaded (playing or paused);
- Nazuna itself is not in the foreground;
- the screen is on;
- the app has the overlay permission.

### Size and position

- Width is the screen width, capped at 600 dp.
  On a phone held upright this is the full width, and the window only drags up and down, like APlayer.
  When the screen is wider than the cap (tablet, phone sideways), the window is 600 dp wide and drags anywhere.
- The window stays fully on screen, and keeps its place when the screen rotates or resizes.
  Save the position as a fraction of the room the window can move in (screen size minus window size, per axis), as Android's own picture-in-picture does.
  0 is flush with the left or top edge, 1 with the right or bottom, so it stays on screen without clamping and a window pushed to an edge stays on that edge.
  Save it only when a drag ends, so passing through a full-width screen doesn't change where it goes on a wide one.
  APlayer reads the width only once; don't copy that.

### Touch

- Unlocked: dragging moves it.
  A tap shows a control bar with previous, play/pause, next, lock, and close; it hides itself after a few seconds.
  Close turns the feature off.
- Locked: touches pass through to the app underneath.
  Use `FLAG_NOT_TOUCHABLE` and set the window alpha to `InputManager.maximumObscuringOpacityForTouch` (0.8).
  From Android 12, a more opaque window blocks touches to the app below.
- While locked, Nazuna posts its own notification ("Floating lyrics locked", tap to unlock).
  Tapping it unlocks, and the notification goes away.
  The usual place for this is a button in the media notification, but `mpv_audio_kit` 0.8.3 supports no custom button except "like", so this is the fallback.
  On Android 13+, ask for the notification permission the first time the user locks.
  If they refuse, locking still works and the settings page can unlock.

### Settings and switches

- Settings page, Android only, near "Lyrics files" (`lib/ui/settings_page.dart`):
  - a "Floating lyrics" switch;
  - a "Locked" switch, shown while floating lyrics are on;
  - a text size control;
  - a few preset colors for the current line;
  - a preview line drawn in the chosen size and color.
    The floating window is hidden while Nazuna is open, so this preview is the only way to see a change.
- The player sheet gets a button to turn floating lyrics on and off, next to the lyrics, queue, and sleep timer buttons (`_FullControls` in `lib/ui/player_sheet.dart`), on Android only.
- Turning it on without the overlay permission opens the system screen for it (`Settings.ACTION_MANAGE_OVERLAY_PERMISSION`).
  When the user comes back with the permission granted, it is on; without it, it stays off.
- All text in the app, the window, and the notification is in English, like the rest of the app.
  Native text goes in `res/values/strings.xml`.

## Out of scope

- Linux.
- Word-by-word highlighting.
- A button in the media notification (needs `mpv_audio_kit` to support custom buttons).
- Lyrics offset adjustment, vertical text, a background behind the text.
- Status bar lyrics, lock screen lyrics.

## Done

- `flutter analyze` is clean and `flutter test` passes.
- On the phone (see the `verify` skill), with a song that has timed lyrics with translations, one with timed lyrics without translations, and one without lyrics:
  - turning it on from settings walks through the permission screen, and the window then appears when Nazuna goes to the background;
  - lines change on time with the app in the background, after a pause, and after a seek; the second line is the translation or the next line as described;
  - the song without lyrics shows "Title - Artist";
  - it hides when Nazuna comes to the foreground and when the screen turns off, and comes back after;
  - unlocked, it drags, and a tap shows controls that work; close turns the setting off;
  - locked, a tap on it reaches the app underneath, the notification appears, and tapping the notification unlocks it;
  - size and color from settings show in the window; position, lock, size, and color survive a restart of the app.
- With `adb shell wm size` set to a tablet size and the phone turned sideways: the window is 600 dp wide, drags in both directions, and stays on screen across rotations.
  Reset with `adb shell wm size reset`.
