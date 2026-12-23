{
  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    git-hooks = {
      url = "github:cachix/git-hooks.nix";

      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-compat.follows = "";
      };
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ inputs.git-hooks.flakeModule ];

      perSystem =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          hookPkgConfig = pkgs.callPackage ./pkg-config.nix { };

          # Flutter's build hooks compile everything again when PATH, a temporary directory or a NIX_ variable changes.
          # Nested shells repeat PATH, and Claude Code puts a randomly named directory first in it.
          stableFlutter = pkgs.writeShellScriptBin "flutter" ''
            unset TMPDIR TMP TEMPDIR TEMP NIX_BUILD_TOP NIX_GCROOT
            PATH=$(printf %s "$PATH" | ${lib.getExe pkgs.gawk} -v RS=: -v ORS=: '!/\/\.claude\/rm-guard\// && !seen[$0]++')
            PATH=''${PATH%:}
            # The first is this script
            exec "$(type -ap flutter | ${lib.getExe pkgs.gnused} -n 2p)" "$@"
          '';
        in
        {
          devShells.default = pkgs.mkShell {
            inputsFrom = [
              config.pre-commit.devShell
              hookPkgConfig
            ];

            env = {
              # libmpv opens its audio outputs with dlopen; Flutter's prebuilt engine needs the rest to link and run, and GTK doesn't bring them.
              LD_LIBRARY_PATH = lib.makeLibraryPath (
                with pkgs;
                [
                  alsa-lib
                  fontconfig
                  libepoxy
                  libpulseaudio
                  pipewire
                  wayland
                ]
              );
            };

            shellHook = ''
              PATH="${stableFlutter}/bin:$PWD/.fvm/flutter_sdk/bin:$HOME/Android/Sdk/platform-tools:$PATH"
            '';

            packages = with pkgs; [
              # keep-sorted start
              clang
              cmake
              fvm
              grim
              hookPkgConfig
              jdk17
              ninja
              nixd
              playerctl
              pulseaudio
              sway
              wtype
              # keep-sorted end
            ];
          };

          pre-commit.settings = {
            hooks = {
              # keep-sorted start block=yes
              actionlint.enable = true;
              betterleaks = {
                enable = true;
                package = pkgs.betterleaks;
                # Scans the files it is given; the official `git --staged` would ignore them.
                entry = "${lib.getExe pkgs.betterleaks} dir --redact --no-banner --verbose";
                types = [ "text" ];
              };
              deadnix.enable = true;
              keep-sorted.enable = true;
              nil = {
                enable = true;
                settings.denyWarnings = true;
              };
              nixfmt.enable = true;
              rumdl = {
                enable = true;
                args = [ "--fix" ];
              };
              statix.enable = true;
              tombi = {
                enable = true;
                package = pkgs.tombi;
                entry = "${lib.getExe pkgs.tombi} format --offline";
                # Not `types = [ "toml" ]`: some lock files are tagged toml too.
                files = "\\.toml$";
              };
              typos.enable = true;
              yamlfmt = {
                enable = true;
                settings.lint-only = false;
              };
              zizmor = {
                enable = true;
                args = [ "--persona=pedantic" ];
              };
              # keep-sorted end
            };
          };
        };

      # Google ships Android's Linux build tools and NDK for x86_64 alone.
      systems = [ "x86_64-linux" ];
    };
}
