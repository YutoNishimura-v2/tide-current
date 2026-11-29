#!/usr/bin/env bash
# Install a pinned XcodeGen release for later workflow steps. Homebrew is not used:
# "iOS screenshots" run 14 (macos-latest) failed in `brew install xcodegen` before any Swift
# was built, while "iOS simulator build" run 14 (macos-15) passed with the same command.
set -euo pipefail

version="2.49.0"
sha256="ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53"
dest="${RUNNER_TEMP:?RUNNER_TEMP is required}/xcodegen-${version}"

mkdir -p "$dest"
curl --fail --silent --show-error --location --retry 3 --retry-delay 5 \
  --output "$dest/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/${version}/xcodegen.zip"
echo "${sha256}  ${dest}/xcodegen.zip" | shasum -a 256 -c -
unzip -q -o "$dest/xcodegen.zip" -d "$dest"
chmod +x "$dest/xcodegen/bin/xcodegen"
echo "$dest/xcodegen/bin" >> "${GITHUB_PATH:?GITHUB_PATH is required}"
