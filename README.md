# nazuna

A music player for Linux, Windows, and Android.

## Features

- Search Chinese by pinyin and kana by romaji, even with letters left out
- Lyrics from the songs or `.lrc` files, word by word when they have the times, also over other apps on Android
- Gapless playback, ReplayGain, an equalizer, and faster or slower play at the same pitch
- A waveform or moodbar as the seek bar
- Favorites and playlists that stay with a song when its file is moved or retagged
- Recently played, most played, and often skipped songs
- M3U playlists, and backups to a file
- A home screen widget on Android

## Download

Get the [latest release](https://github.com/uigleki/nazuna/releases/latest):

- Android 11 or later: `.apk`
- Windows 10 or later: `.zip`, unpack it and run `nazuna.exe`
- Linux, Ubuntu 24.04 or as recent: `.AppImage`

## Build

The Flutter version is in `.fvmrc`; `nix develop -c fvm install` gets it.
On NixOS, Flutter and the Android tools are Google's builds, which run with [nix-ld](https://github.com/nix-community/nix-ld).
Android builds also need the [command-line tools](https://developer.android.com/tools) with `platform-tools`, in `~/Android/Sdk`, and `flutter doctor --android-licenses`.

```sh
nix develop -c flutter run --release   # Linux
nix develop -c flutter build apk --release --target-platform android-arm64   # Android 11 or later
flutter build windows --release   # Windows 10 or later, on Windows with Visual Studio
```

The release APK needs a [signing key](https://docs.flutter.dev/deployment/android#sign-the-app) in `android/key.properties`.

In the dev shell, `flutter test` runs the tests.

## Release

1. Set the new version in `pubspec.yaml`, with a higher number after the `+`.
2. Commit and push it to `main`, and wait for CI to pass.
3. Tag it with that version and push the tag: `git tag -m v0.1.0 v0.1.0 && git push origin v0.1.0`.
4. CI builds the packages and drafts a release.
   Try them, then publish the draft on GitHub.

To get the packages without a release, start the CI workflow by hand: `gh workflow run ci.yml`.

## Name

Named after 及川なずな from 打ち上げ花火、下から見るか？横から見るか？

## License

[AGPL-3.0](LICENSE)
