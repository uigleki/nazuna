{
  lib,
  alsa-lib,
  callPackage,
  copyDesktopItems,
  fetchurl,
  flutter,
  libpulseaudio,
  makeDesktopItem,
  pipewire,
  sqlite,
  xdg-user-dirs,
}:

let
  # The build hook of mpv_audio_kit downloads this file, which the sandbox blocks, as it does that of sqlite3.
  # The release and hash are in its lib/src/internals/libmpv_release.dart and hook/build.dart.
  libmpv = fetchurl {
    url = "https://github.com/ales-drnz/mpv_audio_kit/releases/download/libmpv-r29/libmpv_linux-x86_64.so";
    sha256 = "566156c41224a8616996092008540c731d040e7be755a8e631de63a730c14b51";
  };

  hookPkgConfig = callPackage ./pkg-config.nix { };
in
flutter.buildFlutterApplication {
  pname = "nazuna";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      # keep-sorted start
      ./analysis_options.yaml
      ./assets/icon.svg
      ./assets/tray.png
      ./l10n.yaml
      ./lib
      ./linux
      ./pubspec.lock
      ./pubspec.yaml
      ./shaders
      # keep-sorted end
    ];
  };

  autoPubspecLock = ./pubspec.lock;

  # The one in nixpkgs also fetches SQLCipher, whose hash it only has for some versions.
  customSourceBuilders.sqlite3 = { src, ... }: src;

  postPatch = ''
    cat >> pubspec.yaml <<EOF

    hooks:
      user_defines:
        mpv_audio_kit:
          libmpv: ${libmpv}
        sqlite3:
          source: system
          name: ${lib.getLib sqlite}/lib/libsqlite3.so
    EOF
  '';

  nativeBuildInputs = [ copyDesktopItems ];

  inherit (hookPkgConfig) buildInputs;

  # nixpkgs puts its own pkg-config first
  preBuild = ''
    export PATH=${hookPkgConfig}/bin:$PATH
  '';

  # libmpv opens its audio outputs with dlopen
  extraWrapProgramArgs = [
    "--prefix"
    "LD_LIBRARY_PATH"
    ":"
    (lib.makeLibraryPath [
      alsa-lib
      libpulseaudio
      pipewire
    ])
    "--suffix"
    "PATH"
    ":"
    (lib.makeBinPath [ xdg-user-dirs ])
  ];

  postInstall = ''
    install -Dm644 assets/icon.svg \
      $out/share/icons/hicolor/scalable/apps/io.github.uigleki.nazuna.svg
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "io.github.uigleki.nazuna";
      desktopName = "Nazuna";
      genericName = "Music Player";
      extraConfig = {
        # Plain zh, for zh_CN, zh_SG, and the rest, is Simplified
        "GenericName[ja]" = "ミュージックプレーヤー";
        "GenericName[zh]" = "音乐播放器";
        "GenericName[zh_HK]" = "音樂播放器";
        "GenericName[zh_MO]" = "音樂播放器";
        "GenericName[zh_TW]" = "音樂播放器";
      };
      exec = "nazuna";
      icon = "io.github.uigleki.nazuna";
      categories = [
        "AudioVideo"
        "Audio"
        "Player"
      ];
      startupWMClass = "io.github.uigleki.nazuna";
    })
  ];

  meta = {
    description = "Music player for Linux, Windows, and Android";
    license = lib.licenses.agpl3Only;
    mainProgram = "nazuna";
    platforms = [ "x86_64-linux" ];
  };
}
