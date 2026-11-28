# AuroraMPVKit

Swift package with the mpv players used by Aurora on iPhone, iPad and Apple TV. Each player is one dynamic framework built from LGPL sources without GPL components.

## Products

| Product | Platform | Framework | Module | Built from |
| --- | --- | --- | --- | --- |
| `AuroraMPV` | iOS, iOS Simulator | `MPVKit.xcframework` | `MPVKit` | streamyfin/MPVKit 0.41.0-av5 |
| `AuroraTVMPV` | tvOS, tvOS Simulator | `Libmpv.xcframework` | `Libmpv` | streamyfin/MPVKit 0.41.0-av5 |

The binaries target iOS 18.0 and tvOS 18.0. Device slices are arm64; simulator slices are arm64 and x86_64.

## Swift Package Manager

Pin by revision:

```swift
.package(url: "https://github.com/crazycacti/AuroraMPVKit.git", revision: "<commit>")
```

Then depend on `AuroraMPV` for iOS or `AuroraTVMPV` for tvOS. Each product re-exports its framework module.

## Rebuilding

Both frameworks come from one source build. It needs Xcode, git, make, meson, ninja, nasm, pkg-config, autoconf, automake and gpg.

```sh
scripts/build.sh <tarball-dir> [work-dir]
```

The work directory defaults to `work/`. `scripts/build.sh`:

1. Clones streamyfin/MPVKit at tag `0.41.0-av5`.
2. Removes `--enable-nonfree` from the FFmpeg configure flags, moves FFmpeg from `n8.1` to `n8.1.3` and drops `libsmbclient` from the combined framework.
3. Copies the patches in `patches/` into the upstream libmpv patch folder.
4. Runs the upstream build for `ios`, `isimulator`, `tvos` and `tvsimulator`, builds gmp, Nettle, libtasn1 and GnuTLS with `scripts/build-gnutls.sh` in place of the upstream prebuilt ones, checks that the FFmpeg source is commit `1041abdc962f4cc4f394aa8de9dc5236c0c3b9e7`, then links both frameworks with `scripts/link.sh` and replaces them in the repo.

streamyfin/MPVKit ships GnuTLS 3.8.11 prebuilt by mpvkit/gnutls-build. `scripts/build.sh` removes those steps, and `scripts/build-gnutls.sh` builds gmp, Nettle, libtasn1 and GnuTLS from the official release tarballs before FFmpeg and mpv compile against them. GnuTLS 3.8.12 and later no longer bundle libtasn1, so it is built from its own release; only its LGPL `lib/` is built, never its GPL-3.0 tools or tests. Download each tarball and its `.sig` into `<tarball-dir>` first:

| Tarball | URL | SHA-256 |
| --- | --- | --- |
| gmp-6.3.0.tar.xz | https://gmplib.org/download/gmp/gmp-6.3.0.tar.xz | `a3c2b80201b89e68616f4ad30bc66aee4927c3ce50e33929ca819d5c43538898` |
| nettle-3.10.2.tar.gz | https://ftp.gnu.org/gnu/nettle/nettle-3.10.2.tar.gz | `fe9ff51cb1f2abb5e65a6b8c10a92da0ab5ab6eaf26e7fc2b675c45f1fb519b5` |
| libtasn1-4.21.0.tar.gz | https://ftp.gnu.org/gnu/libtasn1/libtasn1-4.21.0.tar.gz | `1d8a444a223cc5464240777346e125de51d8e6abf0b8bac742ac84609167dc87` |
| gnutls-3.8.14.tar.xz | https://www.gnupg.org/ftp/gcrypt/gnutls/v3.8/gnutls-3.8.14.tar.xz | `7e2d258071f5db9620aa7ff34259331d004f7beafa3eb18560cfaf60acfbf02a` |

The script stops unless each checksum matches and each signature verifies with `gpgv` against the expected signer in `keys/`:

| Tarball | Signer | Primary key fingerprint | Key published at |
| --- | --- | --- | --- |
| gmp, Nettle | Niels Möller | `343C 2FF0 FBEE 5EC2 EDBE F399 F359 9FF8 28C6 7298` | gmplib.org, the Nettle page on lysator.liu.se |
| libtasn1 | Simon Josefsson | `B1D2 BD13 75BE CB78 4CF4 F8C4 D73C F638 C53C 06BE` (signing subkey `A3CC 9C87 0B9D 310A BAD4 CF2F 5172 2B08 FE47 45A2`) | the GNU keyring |
| GnuTLS | Alexander Sosedkin | `E987 AB7F 7E89 6677 76D0 5B3B B0E9 DD20 B29F 1432` (signing subkey `A6AB 53A0 1D23 7A94 F9EE C4D0 4127 48A4 0AFC C2FB`) | the gnutls.org release keyring |

`keys/niels-moller-343C2FF0.asc` and `keys/simon-josefsson-B1D2BD13.asc` are the copies on keys.openpgp.org. The GNU keyring (ftp.gnu.org/gnu/gnu-keyring.gpg) carries the same keys with expiry dates earlier than the signatures. `keys/gnutls-release-keyring.asc` is https://www.gnutls.org/gnutls-release-keyring.gpg. The GnuTLS 3.8.14 tag on gitlab.com/gnutls/gnutls is signed with the same subkey.

The configure flags follow mpvkit/gnutls-build.

To relink an existing build, run `scripts/link.sh <work-dir> ios` or `scripts/link.sh <work-dir> tvos`. It writes `<work-dir>/out-ios/MPVKit.xcframework` or `<work-dir>/out-tvos/Libmpv.xcframework` and does not copy them into the repo.

## License

The frameworks contain mpv, FFmpeg and other libraries under LGPL-2.1-or-later or LGPL-3.0, and libraries under permissive licenses. They are built without GPL components. License texts are in `licenses/`; the LGPL-3.0 text refers to the GPL-3.0 text, so both are included. Notices for every bundled library are in `THIRD-PARTY-NOTICES.txt`.

## Source

[streamyfin/MPVKit](https://github.com/streamyfin/MPVKit) at tag `0.41.0-av5` for both platforms, with the changes in `scripts/build.sh`, the patches in `patches/`, FFmpeg `n8.1.3`, and gmp 6.3.0, Nettle 3.10.2, libtasn1 4.21.0 and GnuTLS 3.8.14 from the tarballs above. The other libraries are the releases that tag pins: mpv `v0.41.0`, OpenSSL `3.3.5`, libass `0.17.4`, dav1d `1.5.2`, lcms2 `2.17.0`, libplacebo `7.360.1`, libdovi `3.3.2`, MoltenVK `1.4.1`, shaderc `2025.5.0`, uchardet `0.0.8`, libbluray `1.4.0` and uavs3d `1.2.1`.
