#!/bin/sh
# Usage: updatefirmware.sh            (FORCE=1 to accept an equal or older release)
#
# Fetches this board's sysupgrade image from a GitHub release, verifies a usign
# signature over the checksum list and the image's sha256, dry-runs
# "sysupgrade -T", and only then flashes. Nothing is flashed on any failure.
# The node's own configuration is ALWAYS kept: release images carry placeholder
# Wi-Fi keys (they are public), so a reset-to-defaults flash would leave a node with a
# publicly known key. Do the first flash of a node by hand with a local image instead.
#
# Release versions are 12-digit timestamps (YYYYMMDDHHMM). A release that is not newer than
# the installed one is refused, so an old signed release cannot be replayed as a downgrade.
#
# HAASMESH_FW_MODE=stage: download, verify and dry-run only, then print "STAGED <version>".
# HAASMESH_FW_MODE=flash: flash what an earlier stage run left (after checking it again). updateall.sh on the
# hub uses the two steps so that no node reboots while another is still downloading through it.
#
# Override for testing / another fork:
#   HAASMESH_FW_REPO=owner/repo  HAASMESH_FW_TAG=firmware  HAASMESH_FW_BASE=<url>
REPO=${HAASMESH_FW_REPO:-usulrasolas/haasmesh}
TAG=${HAASMESH_FW_TAG:-firmware}
BASE=${HAASMESH_FW_BASE:-https://github.com/$REPO/releases/download/$TAG}
PUBKEY=${HAASMESH_FW_PUBKEY:-/etc/haasmesh/firmware.pub}
# Lives outside /etc/config on purpose: sysupgrade keeps /etc/config, this file must come from the new image.
VERFILE=${HAASMESH_FW_VERFILE:-/etc/haasmesh/version}
BOARDFILE=${HAASMESH_FW_BOARDFILE:-/tmp/sysinfo/board_name}
W=${HAASMESH_FW_WORKDIR:-/tmp/fwupdate}
LOCK=${HAASMESH_FW_LOCK:-/tmp/updatefirmware.lock}
MINFREE_KB=${HAASMESH_FW_MINFREE_KB:-30000}

die() { echo "updatefirmware: $*" >&2; exit 1; }

[ $# -eq 0 ] || die "no options accepted (config is always kept)"

# one run at a time; the lock stays in place once a flash is scheduled (the node reboots)
mkdir "$LOCK" 2>/dev/null || die "another update is running or a flash is already scheduled"
SCHEDULED=0
trap '[ "$SCHEDULED" = 1 ] || rmdir "$LOCK" 2>/dev/null' EXIT

[ -s "$PUBKEY" ] && ! grep -q CHANGE_ME "$PUBKEY" || die "no firmware signing key at $PUBKEY"
command -v usign >/dev/null 2>&1 || die "usign is not installed"
[ -r "$BOARDFILE" ] || die "cannot read board name from $BOARDFILE"

board=$(cat "$BOARDFILE")            # e.g. luma,wrtq-329acn
tag=$(echo "$board" | tr ',' '_')    # e.g. luma_wrtq-329acn
echo "Board: $board"

MODE=${HAASMESH_FW_MODE:-all}
flash() { # flash <version> <image>
  echo "Upgrading to $1 with sysupgrade -v $2 in 30 seconds (config kept)"
  sync
  SCHEDULED=1
  ( sleep 30 && sysupgrade -v "$W/$2" > /tmp/updatefirmware.txt 2>&1 ) &
}
if [ "$MODE" = flash ]; then
  [ -s "$W/.staged" ] || { echo "nothing staged on this node"; exit 0; }
  read -r new img < "$W/.staged"
  cd "$W" || die "cannot enter $W"
  # the list was signature-checked when it was staged; make sure the image is still the one it names
  want=$(awk -v f="$img" '{n=$2; sub(/^\*/,"",n)} n==f {print $1}' sha256sums 2>/dev/null)
  [ -n "$want" ] && [ "$want" = "$(sha256sum "$img" 2>/dev/null | cut -d' ' -f1)" ] || { rm -f .staged; die "the staged image changed, not flashing"; }
  rm -f .staged
  flash "$new" "$img"
  exit 0
fi

rm -rf "$W"; mkdir -p "$W"; cd "$W" || die "cannot enter $W"
avail=$(df -k "$W" | awk 'NR==2 {print $4}')
[ "${avail:-0}" -ge "$MINFREE_KB" ] || die "not enough free RAM-disk space in $W (${avail:-?} kB, need $MINFREE_KB)"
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
isver() { case "$1" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) return 0;; *) return 1;; esac; }

get version.txt; verify version.txt
new=$(cat version.txt)
isver "$new" || die "release version '$new' is not a 12-digit timestamp"
cur=$(cat "$VERFILE" 2>/dev/null)
isver "$cur" || cur=000000000000          # installed build predates versioned releases
if [ -z "$FORCE" ] && ! [ "$new" \> "$cur" ]; then
  echo "No new firmware (release $new, installed $cur)"; exit 0
fi

matches=$(awk '{n=$2; sub(/^\*/,"",n); print n}' sha256sums | grep -F -- "-${tag}-squashfs-sysupgrade.")
[ -n "$matches" ] || die "no image for board '$tag' in this release"
[ "$(echo "$matches" | wc -l)" -eq 1 ] || die "more than one image matches '$tag': $matches"
img=$matches
case "$img" in */*|*[!A-Za-z0-9._+-]*) die "unsafe image name '$img'";; esac

echo "Getting $img"
get "$img"; verify "$img"

sysupgrade -T "$img" || die "sysupgrade rejected $img (dry run), not flashing"

if [ "$MODE" = stage ]; then echo "$new $img" > .staged; echo "STAGED $new"; exit 0; fi
flash "$new" "$img"
