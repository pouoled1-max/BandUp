#!/usr/bin/env bash
# Creates BandUp.xcodeproj from project.yml with a pinned XcodeGen release.
set -euo pipefail
VERSION="2.44.1"
cd "$(dirname "$0")/.."
if ! command -v xcodegen >/dev/null; then
  DIR="${RUNNER_TEMP:-/tmp}/xcodegen-$VERSION"
  mkdir -p "$DIR"
  curl -fsSL -o "$DIR/xcodegen.zip" "https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip"
  shasum -a 256 "$DIR/xcodegen.zip"
  unzip -qo "$DIR/xcodegen.zip" -d "$DIR"
  export PATH="$DIR/xcodegen/bin:$PATH"
fi
xcodegen --version
xcodegen generate
