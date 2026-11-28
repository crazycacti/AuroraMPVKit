#!/bin/bash
# Links the LGPL static libraries into one dynamic framework (no Samba):
# ios builds MPVKit.xcframework, tvos builds Libmpv.xcframework. Usage: link.sh <work-dir> <ios|tvos>
set -euo pipefail
WORK=${1:?usage: link.sh <work-dir> <ios|tvos>}
FAMILY=${2:?usage: link.sh <work-dir> <ios|tvos>}
D=$WORK/sf-mpvkit/dist
OUT=$WORK/out-$FAMILY
case "$FAMILY" in
  ios)
    NAME=MPVKit; ID=com.gosynrgy.aurora.mpvkit; VERSION=0.41.0
    DEV_PLAT=ios; DEV_SDK=iphoneos; DEV_TARGET=arm64-apple-ios18.0
    SIM_PLAT=isimulator; SIM_SDK=iphonesimulator; SIM_TARGET=apple-ios18.0-simulator ;;
  tvos)
    NAME=Libmpv; ID=com.gosynrgy.aurora.libmpv; VERSION=1.0.0
    DEV_PLAT=tvos; DEV_SDK=appletvos; DEV_TARGET=arm64-apple-tvos18.0
    SIM_PLAT=tvsimulator; SIM_SDK=appletvsimulator; SIM_TARGET=apple-tvos18.0-simulator ;;
  *) echo "usage: link.sh <work-dir> <ios|tvos>"; exit 1 ;;
esac
rm -rf "$OUT"; mkdir -p "$OUT"
nm -gU "$D/libmpv/$DEV_PLAT/thin/arm64/lib/libmpv.a" 2>/dev/null | awk '$2 ~ /[TDS]/ && $3 ~ /^_mpv_/ {print $3}' | sort -u > "$OUT/exports.txt"

LIBS=(
  FFmpeg/{libavformat,libavfilter,libavcodec,libswscale,libswresample,libavutil,libavdevice}
  libass/libass libharfbuzz/libharfbuzz libfribidi/libfribidi libfreetype/libfreetype libunibreak/libunibreak
  libplacebo/libplacebo libdovi/libdovi lcms2/liblcms2 libshaderc/libshaderc_combined vulkan/libMoltenVK
  libdav1d/libdav1d libuavs3d/libuavs3d libuchardet/libuchardet libbluray/libbluray
  gnutls/libgnutls gnutls/libtasn1 nettle/libhogweed nettle/libnettle gmp/libgmp openssl/libssl openssl/libcrypto
)

link_slice() {
  local plat=$1 arch=$2 sdk=$3 target=$4
  local args=()
  for entry in "${LIBS[@]}"; do
    local dir=${entry%%/*} lib=${entry#*/}
    local f="$D/$dir/$plat/thin/$arch/lib/$lib.a"
    [ -f "$f" ] || { echo "missing $f"; exit 1; }
    args+=("$f")
  done
  xcrun -sdk "$sdk" clang++ -dynamiclib -target "$target" -isysroot "$(xcrun -sdk "$sdk" --show-sdk-path)" \
    -Wl,-force_load,"$D/libmpv/$plat/thin/$arch/lib/libmpv.a" "${args[@]}" \
    -Wl,-exported_symbols_list,"$OUT/exports.txt" -Wl,-dead_strip \
    -install_name "@rpath/$NAME.framework/$NAME" -compatibility_version 1 -current_version 1 \
    -framework AVFoundation -framework AudioToolbox -framework CoreAudio -framework CoreFoundation \
    -framework CoreMedia -framework CoreVideo -framework Metal -framework QuartzCore -framework VideoToolbox \
    -framework Security -framework IOSurface -framework UIKit -framework Foundation -framework CoreGraphics \
    -framework CoreText -framework CoreImage -framework OpenGLES -lbz2 -liconv -lxml2 -lz -lresolv -lexpat \
    -o "$OUT/$plat-$arch.dylib"
}

make_framework() {
  local dir=$1 binary=$2
  local fw="$dir/$NAME.framework"
  mkdir -p "$fw/Headers/mpv" "$fw/Modules"
  cp "$binary" "$fw/$NAME"
  cp "$D"/libmpv/$DEV_PLAT/thin/arm64/include/mpv/*.h "$fw/Headers/mpv/"
  if [ "$FAMILY" = ios ]; then
    cat > "$fw/Headers/MPVKit.h" <<'H'
#include "mpv/client.h"
#include "mpv/render.h"
#include "mpv/render_gl.h"
#include "mpv/stream_cb.h"
H
    cat > "$fw/Modules/module.modulemap" <<'M'
framework module MPVKit {
    umbrella header "MPVKit.h"
    export *
    module * { export * }
}
M
  else
    cat > "$fw/Modules/module.modulemap" <<'M'
framework module Libmpv [system] {
    umbrella "."
    export *
}
M
  fi
  cat > "$fw/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleExecutable</key><string>$NAME</string>
    <key>CFBundleIdentifier</key><string>$ID</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>$NAME</string>
    <key>CFBundlePackageType</key><string>FMWK</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>MinimumOSVersion</key><string>18.0</string>
</dict>
</plist>
P
}

link_slice "$DEV_PLAT" arm64 "$DEV_SDK" "$DEV_TARGET"
link_slice "$SIM_PLAT" arm64 "$SIM_SDK" "arm64-$SIM_TARGET"
link_slice "$SIM_PLAT" x86_64 "$SIM_SDK" "x86_64-$SIM_TARGET"
lipo -create "$OUT/$SIM_PLAT-arm64.dylib" "$OUT/$SIM_PLAT-x86_64.dylib" -output "$OUT/$SIM_PLAT.dylib"

make_framework "$OUT/device" "$OUT/$DEV_PLAT-arm64.dylib"
make_framework "$OUT/simulator" "$OUT/$SIM_PLAT.dylib"
xcodebuild -create-xcframework \
  -framework "$OUT/device/$NAME.framework" \
  -framework "$OUT/simulator/$NAME.framework" \
  -output "$OUT/$NAME.xcframework"
