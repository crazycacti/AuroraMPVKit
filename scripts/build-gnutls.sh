#!/bin/bash
# Builds gmp, nettle, libtasn1 and GnuTLS from the official release tarballs into the streamyfin dist layout that link.sh reads.
# Needs Xcode, autoconf, automake and gpg. Usage: scripts/build-gnutls.sh <tarball-dir> [work-dir]
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
TARBALLS=$(cd "${1:?usage: build-gnutls.sh <tarball-dir> [work-dir]}" && pwd)
WORK=${2:-$ROOT/work}
DIST=$WORK/sf-mpvkit/dist
SRC=$WORK/gnutls-src
MIN_OS=18.0

GMP=gmp-6.3.0.tar.xz
GMP_SHA=a3c2b80201b89e68616f4ad30bc66aee4927c3ce50e33929ca819d5c43538898
NETTLE=nettle-3.10.2.tar.gz
NETTLE_SHA=fe9ff51cb1f2abb5e65a6b8c10a92da0ab5ab6eaf26e7fc2b675c45f1fb519b5
TASN1=libtasn1-4.21.0.tar.gz
TASN1_SHA=1d8a444a223cc5464240777346e125de51d8e6abf0b8bac742ac84609167dc87
GNUTLS=gnutls-3.8.14.tar.xz
GNUTLS_SHA=7e2d258071f5db9620aa7ff34259331d004f7beafa3eb18560cfaf60acfbf02a

NIELS_MOLLER_FPR=343C2FF0FBEE5EC2EDBEF399F3599FF828C67298
GNUTLS_SOSEDKIN_FPR=E987AB7F7E89667776D05B3BB0E9DD20B29F1432
SIMON_JOSEFSSON_FPR=B1D2BD1375BECB784CF4F8C4D73CF638C53C06BE
KEYRINGS=$(mktemp -d)
trap 'rm -rf "$KEYRINGS"' EXIT
gpg --dearmor < "$ROOT/keys/niels-moller-343C2FF0.asc" > "$KEYRINGS/niels-moller.gpg"
gpg --dearmor < "$ROOT/keys/gnutls-release-keyring.asc" > "$KEYRINGS/gnutls.gpg"
gpg --dearmor < "$ROOT/keys/simon-josefsson-B1D2BD13.asc" > "$KEYRINGS/simon-josefsson.gpg"

verify() {
  local file=$1 sha=$2 keyring=$3 primary=$4 status
  [ "$(shasum -a 256 "$TARBALLS/$file" | cut -d' ' -f1)" = "$sha" ] || { echo "checksum mismatch: $file"; exit 1; }
  status=$(gpgv --status-fd 1 --keyring "$KEYRINGS/$keyring" "$TARBALLS/$file.sig" "$TARBALLS/$file" 2>/dev/null) \
    || { echo "signature check failed: $file"; exit 1; }
  # gpgv accepts any key in the keyring; pin the primary key that must have signed.
  echo "$status" | grep -q "^\[GNUPG:\] VALIDSIG .* $primary\$" || { echo "unexpected signer: $file"; exit 1; }
}
verify "$GMP" "$GMP_SHA" niels-moller.gpg "$NIELS_MOLLER_FPR"
verify "$NETTLE" "$NETTLE_SHA" niels-moller.gpg "$NIELS_MOLLER_FPR"
verify "$TASN1" "$TASN1_SHA" simon-josefsson.gpg "$SIMON_JOSEFSSON_FPR"
verify "$GNUTLS" "$GNUTLS_SHA" gnutls.gpg "$GNUTLS_SOSEDKIN_FPR"

build_slice() {
  local plat=$1 arch=$2 sdk=$3 target=$4 host=$5
  local sysroot cc prefix_gmp prefix_nettle prefix_gnutls dir
  sysroot=$(xcrun -sdk "$sdk" --show-sdk-path)
  cc="$(xcrun -sdk "$sdk" -f clang) -arch $arch -isysroot $sysroot -target $target"
  prefix_gmp=$DIST/gmp/$plat/thin/$arch
  prefix_nettle=$DIST/nettle/$plat/thin/$arch
  prefix_gnutls=$DIST/gnutls/$plat/thin/$arch
  dir=$SRC/$plat-$arch
  rm -rf "$dir" "$prefix_gmp" "$prefix_nettle" "$prefix_gnutls"
  mkdir -p "$dir"
  tar -xf "$TARBALLS/$GMP" -C "$dir"
  tar -xf "$TARBALLS/$NETTLE" -C "$dir"
  tar -xf "$TARBALLS/$TASN1" -C "$dir"
  tar -xf "$TARBALLS/$GNUTLS" -C "$dir"
  export CC="$cc" CXX="${cc/clang/clang++}" CPP="$cc -E" CFLAGS="-O2" CXXFLAGS="-O2" LDFLAGS=""
  export PKG_CONFIG_LIBDIR="$prefix_gmp/lib/pkgconfig:$prefix_nettle/lib/pkgconfig:$prefix_gnutls/lib/pkgconfig"
  unset PKG_CONFIG_PATH

  (cd "$dir/${GMP%.tar.xz}" && ./configure --disable-maintainer-mode --disable-assembly --with-pic --enable-static \
    --disable-shared --disable-fast-install --host="$host" --prefix="$prefix_gmp" && make -j8 && make install)

  (cd "$dir/${NETTLE%.tar.gz}" && CPPFLAGS="-I$prefix_gmp/include" LDFLAGS="-L$prefix_gmp/lib" \
    ./configure --disable-assembler --disable-openssl --disable-gcov --disable-documentation --enable-pic \
    --enable-static --disable-shared --disable-dependency-tracking --host="$host" --prefix="$prefix_nettle" \
    --libdir="$prefix_nettle/lib" && make -j8 && make install)

  # Only lib/ is LGPL; the asn1 tools and tests are GPL-3.0, so they are never built.
  (cd "$dir/${TASN1%.tar.gz}" && ./configure --disable-doc --disable-valgrind-tests --with-pic --enable-static \
    --disable-shared --disable-dependency-tracking --host="$host" --prefix="$prefix_gnutls" \
    && make -C lib -j8 && make -C lib install)

  (cd "$dir/${GNUTLS%.tar.xz}" && GMP_CFLAGS="-I$prefix_gmp/include" GMP_LIBS="-L$prefix_gmp/lib -lgmp" \
    ./configure --with-included-unistring --without-brotli --without-idn \
    --without-p11-kit --without-zlib --without-zstd --enable-hardware-acceleration \
    --disable-openssl-compatibility --disable-code-coverage --disable-doc --disable-maintainer-mode \
    --disable-manpages --disable-nls --disable-rpath --disable-tests --disable-tools --disable-full-test-suite \
    --with-pic --enable-static --disable-shared --disable-fast-install --disable-dependency-tracking \
    --host="$host" --prefix="$prefix_gnutls" && make -j8 && make install)
}

build_slice ios arm64 iphoneos "arm64-apple-ios$MIN_OS" arm64-ios-darwin
build_slice isimulator arm64 iphonesimulator "arm64-apple-ios$MIN_OS-simulator" arm64-ios-darwin
build_slice isimulator x86_64 iphonesimulator "x86_64-apple-ios$MIN_OS-simulator" x86_64-ios-darwin
build_slice tvos arm64 appletvos "arm64-apple-tvos$MIN_OS" arm64-tvos-darwin
build_slice tvsimulator arm64 appletvsimulator "arm64-apple-tvos$MIN_OS-simulator" arm64-tvos-darwin
build_slice tvsimulator x86_64 appletvsimulator "x86_64-apple-tvos$MIN_OS-simulator" x86_64-tvos-darwin
