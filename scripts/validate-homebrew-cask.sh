#!/usr/bin/env bash
set -euo pipefail

# The caller stages the verified cask in Homebrew's registered tap.
TOKEN="benmkramer/tap/screenshotmaxxing"
CASK="$(brew --repository benmkramer/tap)/Casks/screenshotmaxxing.rb"
cmp "${1:?Expected the generated cask path}" "$CASK"
ruby -c "$CASK"

# A normal install grants trust, but the publisher never installs the app.
# Give just this cask a fresh trust store for the two checks.
XDG_CONFIG_HOME="$(mktemp -d "${TMPDIR:-/tmp}/screenshotmaxxing-brew-config.XXXXXX")"
export XDG_CONFIG_HOME
trap 'rm -rf "$XDG_CONFIG_HOME"' EXIT
brew trust --cask "$TOKEN"
brew style --cask "$TOKEN"
brew audit --cask --strict --online "$TOKEN"
