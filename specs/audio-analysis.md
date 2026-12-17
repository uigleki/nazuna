# Audio analysis: skip silence, moodbar and waveform seek bar

Build in two steps, in this order, committing each:

1. The analysis and skip silence.
2. The seek bar styles, from the same analysis.

## Goal

**Skip silence** trims silence at the start and end of a song and leaves the middle alone, as MusicBee and AIMP do.
The current implementation in `lib/playback/engine.dart` uses mpv's `silenceremove` filter, which also shortens long gaps in the middle (hidden tracks, quiet passages).
Remove it completely, along with everything that only exists for it (`_trimsStart`, `_resumed`, the re-apply in `seek`), and redo it from an analysis of the file.

**Seek bar styles** let the progress bar show what is in the song, so that the chorus and the quiet parts are easy to find: a moodbar (as in Clementine) or a loudness waveform.

Both come from one background analysis: each file is decoded once and the result cached.

## Decisions

### Analysis

- Decode with a second mpv `Player`, separate from playback and never heard, using mpv's `pcm` audio output (it is compiled into the bundled libmpv) to write raw PCM, downmixed to mono at a low sample rate (high enough for the moodbar's top band), as fast as it decodes.
  Read the PCM and compute the result in an isolate, then delete the temporary file.
  Confirm this works on Android too; if `pcm` is missing there, stop and report rather than pick another decoder.
- `mpv_audio_kit`'s own `stream.waveform` and taps are not usable: the waveform covers only the file playing and has no frequency information, and taps follow the playback clock and drop frames when decoding runs ahead.
- One pass computes:
  - **Where the sound starts and ends**: the time of the first and last sample whose absolute value reaches -60 dBFS (0.001), on the raw file, before ReplayGain.
    This is a fixed value with no setting, so fade-outs are kept.
  - **About 1000 slices** over the song, each holding the energy of three frequency bands (low, mid, high), **not normalized**.
    The moodbar colors are normalized from them when drawn; the loudness of a slice is the sum of the three.
    Follow Clementine's moodbar for the bands and the normalization: `src/moodbar/moodbarbuilder.cpp` in <https://github.com/clementine-player/Clementine>.
    Use its default style only, with no style choice.
- A file that is silent throughout has no start or end, and is never trimmed.
- Cache one small binary file per song under `AppDirs.cache`, keyed by the path, size and modification time, as `lib/library/scanner.dart` keys files.
  A changed file is analyzed again.
  Cleaning up entries of removed files is out of scope.
- Analyze on demand only: the current song first, then the next one in the queue, so it is usually ready before it plays.
  There is no scan of the whole library.
  Nothing is analyzed while skip silence is off and the seek bar style is the plain line.
- A file that can't be analyzed plays untrimmed with the plain bar, and is not retried until it changes.

### Skip silence

- The timeline stays in the file's own time, so lyric timestamps still match.
  The total time shown is the file's full length.
- The song opens at the point where the sound starts.
  It ends where the sound ends, using mpv's per-file `end` (`Media.end`), so the next song follows gaplessly, including the one queued with `setNext`.
- A song whose analysis isn't ready yet starts at once, untrimmed at the start; its end is trimmed as soon as the result arrives.
  Never delay playback for the analysis.
  Check that mpv honors a changed `end` on the file playing; if it doesn't, end the song another way.
- A song resumed part way through (such as after a restart) opens where it was, even if that is in the trimmed start.
- Seeking is held within the sound: a seek into the trimmed start lands where the sound starts, and one into the trimmed end lands just before it ends.
  Restarting a song (Previous) and repeat-one go to where the sound starts.
- The seek bar draws the trimmed ends faded, in every style (see below).
- The setting keeps its name and key.
  Its hint becomes "Silence at the start and end of songs", in all four ARB files (`en`, `ja`, `zh`, `zh_Hant`).

### Seek bar styles

- A new setting, "Seek bar style": **Plain line** (default), **Moodbar**, **Waveform** or **Colored waveform**, with strings in all four ARB files.
- It applies to both seek bars: the full player's and the desktop one with the times at its ends.
- `specs/seek-bar-styles.html` (open it in a browser) shows every style at phone size, in a dark and a light player.
  Follow its shapes, sizes and motion; its data and colors are fake.
- In every style, the skipped ends are a thin, faint line, and the style's shape covers only the part with sound.
- **Moodbar**: a flat, rounded strip in full color throughout, with no shading.
  The position is a rounded vertical handle with a small gap on each side, as Material 3 sliders draw theirs.
  The played part is not dimmed.
- **Waveform**: thin rounded bars mirrored about the middle line, their height the loudness in dB (about -40 to 0 dB from lowest to highest), so quiet passages still show.
  The played part is in the player's accent color and the rest dim, with no separate handle.
- **Colored waveform**: the same bars, each colored by the moodbar at that point.
  The played part is in full color and the rest dimmed.
- In both waveforms the edge between played and not moves a pixel at a time, cutting through the bar it is on, never a whole bar at a time.
- The dimmed parts keep at least 3:1 contrast with the backdrop, in the dark and the light player.
- Until the analysis is ready, the bar shows the plain line, and changes to the chosen style when the result arrives.
- Scrubbing, the bar growing while held, and keyboard and screen reader seeking work as they do today.
- The colors follow the player's brightness, so they work in the light player (`specs/light-player.md`) if it lands first.

## Out of scope

- Shortening silence in the middle of a song, in any form.
- Settings for the threshold or the moodbar style.
- Analyzing the whole library in the background.
- Using the analysis for anything else, such as loudness normalization.

## Done

- `flutter analyze` is clean and `flutter test` passes.
- Unit tests, on generated audio, show that silence, then sound, then 5 s of silence, then sound, then silence gives a start and end at the outer edges only, with the middle gap kept; that an all-silent file gives no trim; and that the slices of a loud passage are louder than those of a quiet one.
- Tests with the fake engine in `test/support.dart` show that the engine is given the start and end, that seeks are held within them, that Previous goes to the start, that a resumed position is kept, and that a song not yet analyzed plays at once.
- A second request for the same unchanged file is served from the cache without decoding.
- Using the `verify` skill on Linux with skip silence on: a song with a silent lead-in starts at the sound, the next song starts as soon as the last sound ends, the silent middle of a song with a hidden track is played in full, and lyrics stay in time.
  Screenshots show each seek bar style with the skipped ends.
