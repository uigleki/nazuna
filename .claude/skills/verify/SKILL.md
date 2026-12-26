---
name: verify
description: Runs the Linux app on a virtual display and sound card, drives it, and records what it plays. Use when verifying a change at runtime.
---

# Verify

`scripts/setup.sh` installs what this needs.
`.claude/skills/verify/desktop` without arguments lists its commands.
The app gets its own home in `build/verify/`; its logs and screenshots are there too.

```sh
flutter build linux --debug
desktop=.claude/skills/verify/desktop
$desktop music
$desktop start
$desktop shot songs        # then look at the picture
$desktop click 356 100     # the cover of the first song plays it
sleep 1; $desktop hear     # peak 4095, 440 Hz
$desktop stop --wipe
```

After a change to the code, build again, then `restart`.

## What to look at

- **Sound:** each test song is a tone with its frequency in the title, or in the file name for the WAV, so `hear` tells which one plays.
  Paused, the peak is 0.
  Give a click a second before `hear`.
- **Rows:** in the list of songs they are 72 px apart, the first at y = 100.
  Take a new `shot` before clicking, because a song added while the app runs moves the rows.
- **Keys:** `space` pauses, `Right` seeks 5 s, `l` opens the lyrics, `Escape` closes the player; `lib/ui/keyboard_shortcuts.dart` has the rest.
- **Following song:** play one, press `Right Right Right`, and wait 6 s.
- **Damaged file:** `broken.mp3` is listed at 0:00; playing it says so and goes on to the next song.
- **New file:** one moved into `build/verify/home/Music` shows up by itself within 4 s.
- **Session:** after `restart`, the song and its position are back, paused.

## Limits

- The songs last 20 s, so a slow check may already hear the next one.
- Debug frames on a software renderer say nothing about smoothness.
- There is no tray, and neither Android nor Windows.
- The warnings about AT-SPI, Atk, and StatusNotifierWatcher in `app.log` come from the bare desktop.
