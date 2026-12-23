# Android: the phone over adb

`adb devices` lists the phone, a 120 Hz test device on its own hotspot.
After it reboots, plug in USB and run `adb tcpip 5555`, then `adb connect` to the hotspot address `adb shell ip -4 addr` shows.

- Wake: `adb shell input keyevent KEYCODE_WAKEUP && adb shell wm dismiss-keyguard`.
- Build: `flutter build apk --release --target-platform android-arm64`.
- Install: `tool/phone install build/app/outputs/flutter-apk/app-release.apk`, which also taps the confirmation that ColorOS shows for an app not yet on the phone and that leaves a plain `adb install` waiting forever.
- Profile builds install beside the release app, as `io.github.uigleki.nazuna.profile`, with their own data.
- Music sits where the user's own phone keeps it, under `/sdcard/syncthing/`.
  Files pushed with adb stay pending, which hides them from the app, until `adb shell content call --uri content://media --method scan_volume --arg external_primary`.
- See it with `adb exec-out screencap -p > FILE.png`, drive it with `adb shell input tap|swipe`, and read `adb logcat`.
  `screenrecord` crashes on this phone; take `screencap` in a loop instead.
