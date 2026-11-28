#!/bin/bash
# Rebuilds MPVKit.xcframework (iOS) and Libmpv.xcframework (tvOS) from streamyfin/MPVKit with GPL, nonfree and Samba left out.
# Needs Xcode, meson, ninja, nasm, pkg-config, autoconf, automake and gpg. Usage: scripts/build.sh <tarball-dir> [work-dir]
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
TARBALLS=${1:?usage: build.sh <tarball-dir> [work-dir]}
WORK=${2:-$ROOT/work}
TAG=0.41.0-av5
FFMPEG_TAG=n8.1.3
FFMPEG_COMMIT=1041abdc962f4cc4f394aa8de9dc5236c0c3b9e7
mkdir -p "$WORK"
if [ ! -d "$WORK/sf-mpvkit" ]; then
  git clone --depth 1 --branch "$TAG" https://github.com/streamyfin/MPVKit.git "$WORK/sf-mpvkit"
fi
cd "$WORK/sf-mpvkit"
MAIN=Sources/BuildScripts/XCFrameworkBuild/main.swift
sed -i '' 's/"--enable-cross-compile", "--enable-libxml2", "--enable-nonfree",/"--enable-cross-compile", "--enable-libxml2",/' "$MAIN"
sed -i '' "s/^            return \"n8\\.1\"\$/            return \"$FFMPEG_TAG\"/" "$MAIN"
grep -q "return \"$FFMPEG_TAG\"" "$MAIN"
sed -i '' -E '/^    try Build(Gmp|Nettle|Gnutls)\(\)\.buildALL\(\)$/d' "$MAIN"
! grep -qE 'Build(Gmp|Nettle|Gnutls)\(\)\.buildALL' "$MAIN"
"$ROOT/scripts/build-gnutls.sh" "$TARBALLS" "$WORK"
sed -i '' '/^            "libsmbclient"$/d' Sources/BuildScripts/create-combined-framework.sh
cp "$ROOT"/patches/*.patch Sources/BuildScripts/patch/libmpv/
# The upstream combine step fails on the slices it does not build; link.sh replaces it.
make build platform=ios,isimulator,tvos,tvsimulator || true
FFMPEG_SRC=$(find "$WORK/sf-mpvkit" -maxdepth 3 -type d -name "FFmpeg-$FFMPEG_TAG" | head -1)
[ -n "$FFMPEG_SRC" ] && [ "$(git -C "$FFMPEG_SRC" rev-parse HEAD)" = "$FFMPEG_COMMIT" ] || { echo "FFmpeg source is not $FFMPEG_TAG ($FFMPEG_COMMIT)"; exit 1; }
for slice in ios/thin/arm64 isimulator/thin/arm64 isimulator/thin/x86_64 tvos/thin/arm64 tvsimulator/thin/arm64 tvsimulator/thin/x86_64; do
  symbols=$(nm "$WORK/sf-mpvkit/dist/FFmpeg/$slice/lib/libavformat.a" 2>/dev/null || true)
  grep -q ' U _gnutls_init$' <<< "$symbols" || { echo "FFmpeg $slice is not built with GnuTLS"; exit 1; }
  grep -q '#define GNUTLS_VERSION "3.8.14"' "$WORK/sf-mpvkit/dist/gnutls/$slice/include/gnutls/gnutls.h" || { echo "GnuTLS $slice is not 3.8.14"; exit 1; }
done
"$ROOT/scripts/link.sh" "$WORK" ios
"$ROOT/scripts/link.sh" "$WORK" tvos
rm -rf "$ROOT/MPVKit.xcframework" "$ROOT/Libmpv.xcframework"
cp -R "$WORK/out-ios/MPVKit.xcframework" "$ROOT/MPVKit.xcframework"
cp -R "$WORK/out-tvos/Libmpv.xcframework" "$ROOT/Libmpv.xcframework"
