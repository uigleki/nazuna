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
          system,
          ...
        }:
        let
          hookPkgConfig = pkgs.callPackage ./pkg-config.nix { };

          androidComposition = pkgs.androidenv.composeAndroidPackages {
            buildToolsVersions = [ "36.0.0" ];
            # The jni package under path_provider builds with CMake and SDK 35.
            cmakeVersions = [ "3.22.1" ];
            includeCmake = true;
            includeNDK = true;
            ndkVersions = [ "28.2.13676358" ];
            platformVersions = [
              "35"
              "36"
            ];
            toolsVersion = null;
          };
        in
        {
          _module.args.pkgs = import inputs.nixpkgs {
            inherit system;

            config = {
              allowUnfree = true;
              android_sdk.accept_license = true;
            };
          };

          packages.default = pkgs.callPackage ./package.nix { };

          devShells.default = pkgs.mkShell {
            inputsFrom = [
              config.pre-commit.devShell
              hookPkgConfig
            ];

            env = {
              ANDROID_HOME = "${androidComposition.androidsdk}/libexec/android-sdk";
              # libmpv opens its audio outputs with dlopen.
              LD_LIBRARY_PATH = lib.makeLibraryPath [
                pkgs.alsa-lib
                pkgs.libpulseaudio
                pkgs.pipewire
              ];
            };

            # Each shell gets a temporary directory of its own, and Flutter's build hooks compile everything again when it changes.
            shellHook = "unset TMPDIR TMP TEMPDIR TEMP NIX_BUILD_TOP";

            packages = with pkgs; [
              # keep-sorted start
              androidComposition.androidsdk
              flutter
              grim
              hookPkgConfig
              jdk17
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
              dart-format = {
                enable = true;
                package = pkgs.flutter;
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
