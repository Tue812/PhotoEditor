#!/bin/bash
# Fetches ONNX Runtime for iOS into ios/onnxruntime.
#
# The CocoaPods archives on download.onnxruntime.ai are unavailable
# (https://github.com/microsoft/onnxruntime/issues/34408), so this uses
# Microsoft's NuGet package for the binary and the matching GitHub release
# commit for the Objective-C sources. ios/Podfile runs it automatically.
#
# To upgrade, change the values below and the versions in both podspecs.
set -euo pipefail

VERSION=1.22.0
NUPKG_SHA512=cdbddeaa42fa8473c6cd9800aecb931fd556754b38a2829324705717a6597d0b0fbf332875a004bf7bbaf73c2da8abb0509fc33dcf22fae2a8c97333770aab3e
SOURCE_COMMIT=f217402897f40ebba457e2421bc0a4702771968e

root="$(cd "$(dirname "$0")/../ios/onnxruntime" && pwd)"
stamp="$VERSION $NUPKG_SHA512 $SOURCE_COMMIT"
c="$root/onnxruntime-c"
objc="$root/onnxruntime-objc"

if [ "$(cat "$root/.version" 2>/dev/null || true)" = "$stamp" ] &&
  [ -d "$c/onnxruntime.xcframework" ] && [ -d "$c/Headers" ] && [ -d "$objc/objectivec" ]; then
  exit 0
fi

tmp="$(mktemp -d "$root/.download.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

echo "Downloading ONNX Runtime $VERSION for iOS (about 116 MB)..."
curl -fsSL --retry 3 -o "$tmp/ort.nupkg" \
  "https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/$VERSION/microsoft.ml.onnxruntime.$VERSION.nupkg"
echo "$NUPKG_SHA512  $tmp/ort.nupkg" | shasum -a 512 -c - >/dev/null || {
  echo "error: checksum mismatch for the ONNX Runtime package" >&2
  exit 1
}
unzip -q "$tmp/ort.nupkg" 'runtimes/ios/native/onnxruntime.xcframework.zip' LICENSE -d "$tmp/nuget"
unzip -q "$tmp/nuget/runtimes/ios/native/onnxruntime.xcframework.zip" -d "$tmp/xc"

git init -q "$tmp/src"
git -C "$tmp/src" remote add origin https://github.com/microsoft/onnxruntime.git
git -C "$tmp/src" sparse-checkout set objectivec
git -C "$tmp/src" fetch -q --depth 1 --filter=blob:none origin "$SOURCE_COMMIT"
git -C "$tmp/src" -c advice.detachedHead=false checkout -q FETCH_HEAD

rm -rf "$root/.version" "$c/onnxruntime.xcframework" "$c/Headers" "$objc/objectivec"
mv "$tmp/xc/onnxruntime.xcframework" "$c/"
cp -R "$c/onnxruntime.xcframework/ios-arm64/onnxruntime.framework/Headers" "$c/Headers"
cp "$tmp/nuget/LICENSE" "$c/LICENSE"
mv "$tmp/src/objectivec" "$objc/"
cp "$tmp/src/LICENSE" "$objc/LICENSE"
echo "$stamp" > "$root/.version"
echo "ONNX Runtime $VERSION is ready."
