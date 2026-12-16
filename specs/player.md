# Player

## Goal

A local music player for Linux and Android that feels close to perfect: fluid, natural, and designed to the current state of the art.
The user built this because every player they tried falls short.
The nearest is [APlayer](https://github.com/rRemix/APlayer) on Android: the right features, but not thoroughly elegant.

Feel is the product.
When a feature and the feel compete, ship fewer features.

## Decisions

### Who decides what

Where design or engineering has a clearly better answer, take it without asking.
Ask the user only when several answers are equally current and the choice is a matter of human taste; show those side by side instead of describing them.

### Look and motion

[player-prototype.html](player-prototype.html) is the reference for look, gestures, and motion.
Open it in a browser.
Match its feel and improve on it; its code, its spring constants, and its missing features are not requirements.

- The mini player and the full player are one continuous surface, not two pages.
- Anything that follows a finger is spring driven: it tracks one to one, inherits the release velocity, and can be grabbed or reversed mid-flight.
- The full player is always dark, over a slowly moving blur of the cover.
  Text stays readable over any cover, including white ones.
- The rest of the app follows the system's light or dark theme, tinted from the current cover.
- Shapes respond to state, as the play button and the progress wave do.
- The phone layout keeps frequent controls within thumb reach.
  Android's predictive back collapses the full player under the finger.
- The desktop is its own layout, not a stretched phone: cover and lyrics side by side, hover states, right-click menus, and full keyboard control.
- When the system asks for reduced motion, movement becomes short fades and the background holds still.

### Library

- Sections: Songs, Artists, Albums, Folders, Playlists.
  Songs comes first, with search and a prominent Shuffle always at hand.
  Settings can reorder and hide sections.
- The design must work for a library of singles.
  The user's has 251 songs across 243 albums, so an album wall is a poor home screen.
- On Linux, the library is the XDG music directory until the user picks other folders.
  Follow symlinks: the user's music folders are symlinks into a read-only store.
- On Android, find music through the system's media library, so no setup is needed beyond the permission.
  Folders can be excluded.
- Pick up added, changed, and removed files without a manual rescan.
- Read the multi-value `ARTISTS` tag, so a featured artist's page lists every song they are on.
  Display `ARTIST` as written.
  Without `ARTISTS`, treat `ARTIST` as one name rather than guessing where to split it.
- Treat multiple genres as separate values.
- Choose the CJK font by the `LANGUAGE` tag, so Japanese songs get Japanese glyph shapes and Chinese songs get Chinese ones.
- Search ignores case, width, and accents, and finds Chinese titles by pinyin.
- Song names, artists, and lyrics appear exactly as tagged.

### Playback

- Gapless, with volume evened out by existing ReplayGain tags without clipping.
- Formats: FLAC, MP3, AAC, ALAC, Opus, Vorbis, and WAV.
- Playing a song queues the list it was in.
  The queue can be viewed and reordered, with Play next and Add to queue.
- Shuffle plays every song once before repeating any, including newly added ones.
  Repeat can be off, all, or one.
- Reopening the app restores the queue, song, and position, paused.
- A sleep timer, with the option to finish the current song.
- Linux: MPRIS, including shuffle, repeat, seek, volume, and raising the window.
- Android: media notification, lock screen, headset buttons, and audio focus.
  Unplugging headphones pauses.
- Closing the desktop window keeps playing if music is playing, and quits otherwise.
  A setting makes it always quit.
  Launching again returns to the running instance.

### Lyrics

- Read lyrics embedded in the file, then a `.lrc` file beside it.
  Timed LRC text is often stored in the ordinary lyrics tag.
- Timed lyrics follow the song.
  Tapping a line seeks to it, and scrolling by hand pauses following until the user returns to it.
- Show untimed lyrics as plain text.
  With no lyrics, the player looks complete rather than empty.

### Favorites and playlists

- Favorites and playlists live in the app's own data, separately on each device.
  A folder named `favorites` has no special meaning.
- They survive a file being renamed or moved.
- Playlists can be created, renamed, reordered, and deleted, with undo.

### Platforms

- The app never writes to music files.
- Android 11 (API 30) is the minimum.
  Do not add workarounds for older or low-end devices, or tone down the design for them.
- The interface is in English.
- For now this is for personal use: a Nix package and a release APK.
  A store release may follow, so request only permissions the features need.

### Starting points

Facts checked in December 2026, to save repeating the search:

- Flutter 3.50.1 is in the dev shell.
  Impeller is on by default on Linux since 3.47.
- `package:flutter/material.dart` is deprecated in favor of [`material_ui`](https://pub.dev/packages/material_ui).
- The audio engine is open.
  Candidates include [`mpv_audio_kit`](https://pub.dev/packages/mpv_audio_kit) and `just_audio` with `just_audio_media_kit`.
  Prove gapless playback, ReplayGain, and a Nix build on both platforms before building on one; `mpv_audio_kit` downloads libmpv during the build, which the Nix sandbox blocks.
- [`audio_service_mpris`](https://pub.dev/packages/audio_service_mpris) 0.2.1 lacks raise, shuffle, volume, and real repeat status, so it does not meet the MPRIS requirement as is.

## Out of scope

Wanted later, each with its own spec:

- Tag editing, behind a setting that is off by default so that carefully tagged files can't be changed by accident
- Equalizer, floating lyrics, and home screen widgets
- Finding lyrics and covers online
- WebDAV and other remote sources

Not planned: syncing files, favorites, or playlists between devices.

## Done

- `nix build` produces a Linux app that runs, and the dev shell builds a release APK that runs on an emulator or device.
- Automated tests cover scanning through symlinks, tag and LRC parsing, search, shuffle, queue restore, and favorites surviving a rename.
- Scanning `~/Music` finds every audio file with its title, artists, and cover, and leaves every file unchanged.
- A recording of two adjoining test tones shows no gap, and ReplayGain changes the measured output level as tagged.
- `playerctl` can drive every MPRIS feature listed above, and closing and relaunching the window behaves as described.
- In profile mode on the user's 120 Hz display, 99% of frames finish within 8.3 ms while opening the player, scrolling Songs, and following lyrics.
  A list of 10,000 songs scrolls equally well.
- Tests interrupt the player's opening halfway and confirm it continues from its current position and velocity.
- Screenshots of each screen, in light and dark, at phone and desktop sizes, have been compared with the prototype and corrected.
  Include a white cover, a missing cover, very long titles, and an empty library.
- Anything that could not be checked, such as smoothness on a real phone, is reported to the user as unchecked.
