#!/usr/bin/env bash
set -euo pipefail

component_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${component_root}/../.." && pwd)"
output="${1:-${repo_root}/dist/Fidelius.app}"
version="${FIDELIUS_VERSION:-0.0.0}"
bundle_version="${version}"
if [[ ! "${bundle_version}" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
  bundle_version="0.0.0"
fi
binary="${output}/Contents/MacOS/fidelius-ui"
resources="${output}/Contents/Resources"

rm -rf "${output}"
mkdir -p "$(dirname "${binary}")" "${resources}"
cp "${component_root}/Info.plist" "${output}/Contents/Info.plist"
cp "${component_root}/Resources/AppIcon.icns" "${resources}/AppIcon.icns"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${bundle_version}" "${output}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${bundle_version}" "${output}/Contents/Info.plist"

sources=("${component_root}"/Sources/*.swift)
swiftc -O -target arm64-apple-macos13.0 "${sources[@]}" -o "${binary}"

codesign --force --sign - "${output}" >/dev/null
