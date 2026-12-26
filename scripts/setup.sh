#!/usr/bin/env bash
# The setup script of the Claude Code cloud environment: paste it into the environment's settings.
# It starts in the directory that holds the repository.
set -o errexit -o nounset -o pipefail

version=$(jq -r .flutter nazuna/.fvmrc)

{
  curl --fail --silent --show-error --location --retry 3 "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_$version-stable.tar.xz" |
    tar --extract --xz --no-same-owner --directory /opt
  ln --symbolic --force /opt/flutter/bin/{flutter,dart} /usr/local/bin
} &
flutter=$!

apt-get update
apt-get install --yes clang cmake ninja-build pkg-config libgtk-3-dev xvfb xdotool scrot pulseaudio

wait "$flutter"
cd nazuna
flutter pub get --enforce-lockfile
