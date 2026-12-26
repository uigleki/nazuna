#!/usr/bin/env bash
# Sets up the Claude Code cloud environment, whose setup script is `bash nazuna/scripts/setup.sh`.
set -o errexit -o nounset -o pipefail

version=$(jq -r .flutter nazuna/.fvmrc)

{
  curl --fail --silent --show-error --location --retry 3 "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_$version-stable.tar.xz" |
    tar --extract --xz --no-same-owner --directory /opt
  ln --symbolic --force /opt/flutter/bin/{flutter,dart} /usr/local/bin
} &
flutter=$!

apt-get update
apt-get install --yes pkg-config libgtk-3-dev xvfb xdotool scrot pulseaudio

wait "$flutter"
cd nazuna
flutter pub get --enforce-lockfile
