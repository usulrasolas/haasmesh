#!/bin/sh
# Usage: updatefirmware.sh [-n]      -n = do not keep config (reset to defaults)
#
# Fetches this board's sysupgrade image from a GitHub release, verifies a usign
# signature over the checksum list and the image's sha256, dry-runs
# "sysupgrade -T", and only then flashes. Nothing is flashed on any failure.
#
# FORCE=1 reflashes even if the version is unchanged.
# Override for testing / another fork:
#   HAASMESH_FW_REPO=owner/repo  HAASMESH_FW_TAG=firmware  HAASMESH_FW_BASE=<url>
REPO=${HAASMESH_FW_REPO:-usulrasolas/haasmesh}
TAG=${HAASMESH_FW_TAG:-firmware}
BASE=${HAASMESH_FW_BASE:-https://github.com/$REPO/releases/download/$TAG}
PUBKEY=${HAASMESH_FW_PUBKEY:-/etc/haasmesh/firmware.pub}
VERFILE=${HAASMESH_FW_VERFILE:-/etc/config/sysupgrade.version.txt}
BOARDFILE=${HAASMESH_FW_BOARDFILE:-/tmp/sysinfo/board_name}
W=${HAASMESH_FW_WORKDIR:-/tmp/fwupdate}

die() { echo "updatefirmware: $*" >&2; exit 1; }

case "$1" in
  "") KEEP="" ;;
  -n) KEEP="-n" ;;
  *)  die "unknown option '$1' (only -n is accepted)" ;;
esac

[ -s "$PUBKEY" ] && ! grep -q CHANGE_ME "$PUBKEY" || die "no firmware signing key at $PUBKEY"
command -v usign >/dev/null 2>&1 || die "usign is not installed"
[ -r "$BOARDFILE" ] || die "cannot read board name from $BOARDFILE"

board=$(cat "$BOARDFILE")            # e.g. luma,wrtq-329acn
tag=$(echo "$board" | tr ',' '_')    # e.g. luma_wrtq-329acn
echo "Board: $board"

rm -rf "$W"; mkdir -p "$W"; cd "$W" || die "cannot enter $W"
get() { wget -q -O "$1" "$BASE/$1" || die "download failed: $BASE/$1"; }

get sha256sums
get sha256sums.sig
usign -V -m sha256sums -p "$PUBKEY" -x sha256sums.sig || die "BAD SIGNATURE on sha256sums, refusing to continue"

# every file we use must match the signed list
verify() {
  want=$(awk -v f="$1" '{n=$2; sub(/^\*/,"",n)} n==f {print $1}' sha256sums)
  [ -n "$want" ] || die "$1 is not in the signed checksum list"
  have=$(sha256sum "$1" | cut -d' ' -f1)
  [ "$want" = "$have" ] || die "checksum mismatch for $1"
}

get version.txt; verify version.txt
if [ -z "$FORCE" ] && cmp -s version.txt "$VERFILE"; then
  echo "No new firmware"; exit 0
fi

matches=$(awk '{n=$2; sub(/^\*/,"",n); print n}' sha256sums | grep -F -- "-${tag}-squashfs-sysupgrade.")
[ -n "$matches" ] || die "no image for board '$tag' in this release"
[ "$(echo "$matches" | wc -l)" -eq 1 ] || die "more than one image matches '$tag': $matches"
img=$matches

echo "Getting $img"
get "$img"; verify "$img"

sysupgrade -T "$img" || die "sysupgrade rejected $img (dry run), not flashing"

echo "Upgrading with sysupgrade -v $KEEP $img in 30 seconds"
sync
( sleep 30 && sysupgrade -v $KEEP "$W/$img" > /tmp/updatefirmware.txt 2>&1 ) &
