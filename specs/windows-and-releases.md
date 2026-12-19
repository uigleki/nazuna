# Windows, tray icons, and releases

## Goal

Nazuna runs on Windows as well as it does on Linux, so the user and a few friends can use it there.
CI checks every push, and a version tag later packages every platform, so that nobody has to build by hand.

The user has a Windows PC but only wants to touch it once or twice around a release.
CI therefore has to catch whatever it can on Windows.

## Decisions

### Windows

- Windows 10 and later, x64.
- It has every desktop feature Linux has: the Linux interface is the desktop interface, not a copy to maintain beside it.
  `LinuxPlatform` in `lib/platform/platform.dart` mixes the two today, and the interface checks for it by name.
- Closing the window behaves as on Linux: it hides while music plays, unless `quitOnClose` is set, and a hidden app quits when the queue ends.
- Starting the app again shows the running window instead of opening a second one.
- The media keys and the system media panel work through the media session of `mpv_audio_kit`, which already supports Windows.
  MPRIS stays on Linux only.
- The default music folder is the one Windows reports, since users move it, often to OneDrive or another drive.
- The app's own files go in the standard per-user folders, not beside the program.
- Playlists must work with drive letters, backslashes, network shares, and paths that differ only in case.
  `readM3u` in `lib/library/m3u.dart` turns every backslash into a slash before it looks up the path.

### Tray icon, on Linux and Windows

- It is there for as long as the app runs.
- A left click shows the window.
  The menu has: show window, play or pause, previous, next, quit.
- Quit always quits, even while music plays.
- The menu is in the app's language, and follows a change of it.
- On Linux it is a StatusNotifierItem over the `dbus` package the app already uses.
  Many desktops have no tray, so it is never the only way back to the window: without one, everything works as it does today.

### CI

- The shape is that of the user's `uigleki/zipnao` workflow: one workflow, where checks gate the packages and the packages gate the release.
- Every action is at its latest release when the workflow is written.
  Look each one up on GitHub: neither memory nor the user's other repositories are current.
- Nothing updates the actions on a schedule: no `dependabot.yml`, since the user doesn't want its pull requests.
- Every push to `main` and every pull request runs the hooks of `flake.nix`, `flutter analyze`, and the tests on Linux, plus the tests and a release build on Windows.
- CI uses the Flutter version that `flake.lock` gives.
  A mismatch fails the run, so the two can't drift apart.
- A `v*` tag, or a run started by hand, builds all three packages in parallel.
  Only a tag makes a release.
- The release is a draft with generated notes.
  The user tries it, then publishes it.
- A tag that differs from the version in `pubspec.yaml` fails before anything is built.
- A new push cancels the older run of its branch, but nothing cancels the run of a tag.
- Only the release job may write to the repository.
  GitHub's own actions are used by major version, such as `@v7`, and third-party ones are pinned to a commit.

### Packages

| Platform | File |
| :--- | :--- |
| Windows | x64 zip, unpack and run, with the Visual C++ runtime inside |
| Linux | x86_64 AppImage |
| Android | arm64 APK, signed |

- The AppImage is built on Ubuntu 24.04, and doesn't need libfuse2 installed.
- The Nix package stays as it is.

### Android signing key

- It is the user's existing key: another one would stop installed copies from updating.
- The keystore, in base64, and its passwords and alias are separate secrets.
  GitHub can't reliably hide a whole `key.properties` in logs when it is one secret.
- They are in a GitHub environment named `release`, which only `main` and `v*` tags can use.
  Pull requests never get them.
- Only the user uploads them.
  Give them the exact commands, reading from the local `android/key.properties`, and never print the values.

## Out of scope

- iOS and macOS: the user has neither device.
- deb, rpm, Flatpak, a Windows installer, the Microsoft Store, Google Play, and signing the Windows build.
- ARM builds for Linux and Windows.
- Automatic updates.
- Pushing a `v*` tag: the user does that once the main features are stable.
- Making the repository public: the user does that, or asks for it.

## Done

- CI is green on `main`, with the tests passing on Windows as well as Linux.
- On the Windows runner, the packaged app starts from the unpacked zip on a folder holding `test/fixtures`.
  A screenshot, kept as an artifact, shows the songs, and the builder has looked at it.
- The same run shows that a second start leaves one process, and that closing the window while idle ends it.
- In `tool/headless`, with a tray host running, the icon appears and every menu entry works.
  Without one, the app logs no error and still comes back when started again.
- A run started by hand produces all three packages and no release.
  The AppImage starts on a system without Nix, such as the runner, and the APK carries the user's certificate.
- `README.md` and the descriptions in `pubspec.yaml`, `package.nix`, and `AGENTS.md` name Windows, and the README says how to make a release.
- The user has a short list of what only a person can judge on the Windows PC: sound, smoothness, media keys, the tray, and Chinese and Japanese text.
