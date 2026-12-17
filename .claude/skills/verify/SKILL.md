---
name: verify
description: Runs the app on the headless Linux desktop or the Android phone and observes a change. Use when verifying a change at runtime.
---

# Verify

## Linux: `tool/headless`

Its commands are in `tool/headless` without arguments.
The app is a debug build on `~/Music`, with its own data in `build/headless/`; `stop --wipe` starts the next run from a fresh profile.
Native changes under `linux/` need `stop` and `start`, not `reload`.

- **Hold a gesture to see it.**
  Run `tool/headless drag X1 Y1 X2 Y2 4000 &`, then `shot` every 0.4 s while it is held; `wait` before the next command.
- **Scrollbar thumb:** it takes a press only while shown, so `scroll X Y down 1` and `scroll X Y up 1` right before the `drag`.
  It sits 6 px from the right edge and starts just under the header: about (406, 85) at 412x892, (1175, 100) at 1180x760.
  `scroll X Y up 400` reaches the top of the list.
- **Tabs:** at phone width a mouse cannot bring back a tab that scrolled out of view.
  `size 1180x760` gives the sidebar.
- **Keys:** `key` and `type` drop keystrokes now and then.
  Check text fields with a `shot` and repeat what is missing; the search field's ✕ clears it.
- After `stop --wipe` every song has the same added time, so “Recently added” shows title order.

## Probes

Debug frames are many times slower: judge smoothness with `tool/frame_probe.dart` or from `nix run` (release).
`tool/engine_probe.dart` plays files back to back, for recording gapless playback and ReplayGain.
Each probe says at its top how to run it.

## Android

To verify on the Android phone, see [android.md](android.md).
