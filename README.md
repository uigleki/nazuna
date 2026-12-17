# nazuna

A music player for Linux and Android.

## Build

```sh
nix run                        # Linux
nix develop -c flutter build apk --release   # Android 11 or later
```

The release APK needs a [signing key](https://docs.flutter.dev/deployment/android#sign-the-app) in `android/key.properties`.

In the dev shell, `flutter test` runs the tests.

## Name

Named after 及川なずな from 打ち上げ花火、下から見るか？横から見るか？

## License

[AGPL-3.0](LICENSE)
