#!/bin/sh
# Build-host helper (not run on nodes). Packages sysupgrade images for release.
# Usage: signrelease.sh <usign-secret-key> <version-file> <image>...
#   version-file = the files/etc/config/sysupgrade.version.txt baked into the images
# Writes ./release/{images,version.txt,sha256sums,sha256sums.sig}
set -e
[ $# -ge 3 ] || { echo "usage: $0 <secret-key> <version-file> <image>..." >&2; exit 1; }
key=$(cd "$(dirname "$1")" && pwd)/$(basename "$1"); ver=$2; shift 2   # absolute: we cd below
rm -rf release; mkdir release
cp "$ver" release/version.txt
for f in "$@"; do cp "$f" release/; done
cd release
sha256sum $(ls | grep -v '^sha256sums') > sha256sums
usign -S -m sha256sums -s "$key" -x sha256sums.sig
echo "Release files in $(pwd):"; ls -l
