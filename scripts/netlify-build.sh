#!/usr/bin/env bash
# Builds the Flutter app for the web on Netlify, whose build image has no
# Flutter. The version matches the one the App workflow tests with.
set -euo pipefail

FLUTTER_VERSION=3.50.1
SDK="$HOME/flutter-$FLUTTER_VERSION"

if [ ! -x "$SDK/flutter/bin/flutter" ]; then
  mkdir -p "$SDK"
  curl -fsSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
    | tar -xJ -C "$SDK"
fi
git config --global --add safe.directory "$SDK/flutter"
export PATH="$SDK/flutter/bin:$PATH"

cd app
flutter build web --release --no-web-resources-cdn
