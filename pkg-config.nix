# Flutter hides PKG_CONFIG_PATH from build hooks, so the one of cnativeapi, under tray_manager, needs a pkg-config that knows its libraries.
{
  lib,
  gtk3,
  libx11,
  libxi,
  makeWrapper,
  pkg-config,
  runCommand,
}:

runCommand "pkg-config-for-hooks"
  {
    nativeBuildInputs = [
      makeWrapper
      pkg-config
    ];
    buildInputs = [
      gtk3
      libx11
      libxi
    ];
  }
  ''
    makeWrapper ${lib.getExe pkg-config} $out/bin/pkg-config \
      --prefix PKG_CONFIG_PATH : "$PKG_CONFIG_PATH"
  ''
