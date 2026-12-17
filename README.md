# nazuna

A music player for Linux and Android.

## Build

```sh
nix run                        # Linux
nix develop -c flutter build apk --release   # Android 11 or later
```

The release APK needs a [signing key](https://docs.flutter.dev/deployment/android#sign-the-app) in `android/key.properties`.

In the dev shell, `flutter test` runs the tests, and two probes check what they cannot:

- `flutter run --profile -d linux -t tool/frame_probe.dart` measures frame times.
- `tool/engine_probe.dart` plays given files back to back, for recording gapless playback and ReplayGain.
- `tool/headless` runs the app on an invisible desktop of its own, to click through it, take screenshots, and hot reload; run it without arguments for its commands.

## Name

Named after 及川なずな from 打ち上げ花火、下から見るか？横から見るか？

## License

[AGPL-3.0](LICENSE)
