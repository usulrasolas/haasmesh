#!/bin/sh
# Build-host helper (not run on nodes). Packages RELEASE images for publishing.
# Usage: signrelease.sh <usign-secret-key> <version-file> <image>...
#   version-file = haasmesh-version.txt written by setupnodebuild.sh (same for every device)
#   images       = sysupgrade images built with "setupnodebuild.sh --publish" and
#                  "make EXTRA_IMAGE_NAME=release" ONLY (the name must contain -release-;
#                  local images contain your Wi-Fi keys and must never be uploaded)
# Writes ./release/{images,version.txt,sha256sums,sha256sums.sig}; refuses if ./release exists.
set -e
die() { echo "signrelease: $*" >&2; exit 1; }
[ $# -ge 3 ] || die "usage: $0 <secret-key> <version-file> <image>..."
[ -f "$1" ] || die "secret key not found: $1"
seckey=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); ver=$2; shift 2
here=$(cd "$(dirname "$0")" && pwd)
pub=${HAASMESH_PUBKEY:-$here/../etc/haasmesh/firmware.pub}
if grep -q CHANGE_ME "$pub" 2>/dev/null; then die "commit your real public key to $pub first (nodes verify against it)"; fi
command -v usign >/dev/null 2>&1 || die "usign not found in PATH"

v=$(cat "$ver")
case "$v" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) ;; *) die "version '$v' must be 12 digits (YYYYMMDDHHMM)";; esac
[ ! -e release ] || die "./release already exists; remove it yourself first"

seen=""
for f in "$@"; do
  [ -f "$f" ] || die "not a file: $f"
  b=$(basename "$f")
  case "$b" in *[!A-Za-z0-9._+-]*) die "unsafe file name: $b";; esac
  case "$b" in *-squashfs-sysupgrade.*) ;; *) die "not a sysupgrade image: $b";; esac
  # local images (Wi-Fi keys inside) and release images are otherwise named the same; release builds
  # are made with "make EXTRA_IMAGE_NAME=release", which puts -release- into the file name
  # setupnodebuild.sh marks every LOCAL build in its image file names; such an image has keys inside
  case "$b" in *local-keys-inside*) die "$b is a LOCAL image (Wi-Fi keys, password hash and SSH keys inside): never publish it. Rebuild with setupnodebuild.sh --publish";; esac
  case "$b" in *-release-*) ;; *) die "$b is not marked as a release build: rebuild with setupnodebuild.sh --publish and 'make EXTRA_IMAGE_NAME=release'";; esac
  tag=$(echo "$b" | sed -n 's/^.*-\([a-z0-9]*_[a-z0-9_.-]*\)-squashfs-sysupgrade\..*$/\1/p')
  [ -n "$tag" ] || die "cannot work out the board name of $b"
  case " $seen " in *" $tag "*) die "two images for board '$tag' (stale build in the list?)";; esac
  seen="$seen $tag"
done

mkdir release
cp "$ver" release/version.txt
names=""
for f in "$@"; do cp "$f" release/; names="$names $(basename "$f")"; done
cd release
sha256sum version.txt $names > sha256sums
usign -S -m sha256sums -s "$seckey" -x sha256sums.sig
if ! usign -V -q -m sha256sums -p "$pub" -x sha256sums.sig; then
  cd ..; rm -rf release
  die "signature does not verify with $pub: wrong secret key for the committed public key?"
fi
echo "Release $v files in $(pwd):"; ls -l
echo "Upload only if every image was built with --publish."
