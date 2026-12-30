# Install the latest SIGNED haasmesh scripts on this node and re-run setupnode.sh.
#
# The scripts run as root, so a node installs only a release signed with your firmware signing key
# (script/signscripts.sh makes one). It checks the signature over the checksum list, then the
# checksums, and refuses a release that is not newer than what it runs. Nothing is replaced on any failure.
# Override for testing / another fork: HAASMESH_REPO=owner/repo  HAASMESH_SC_TAG=scripts  HAASMESH_SC_BASE=<url>
REPO=${HAASMESH_REPO:-usulrasolas/haasmesh}
TAG=${HAASMESH_SC_TAG:-scripts}
BASE=${HAASMESH_SC_BASE:-https://github.com/$REPO/releases/download/$TAG}
PUBKEY=${HAASMESH_FW_PUBKEY:-/etc/haasmesh/firmware.pub}
ROOT=${HAASMESH_SC_ROOT:-/root}
VERFILE=${HAASMESH_SC_VERFILE:-/etc/haasmesh/scripts-version}   # version of the scripts installed by this updater
FWVER=${HAASMESH_FW_VERFILE:-/etc/haasmesh/version}             # version of the firmware image (its scripts are that old)
W=${HAASMESH_SC_WORKDIR:-/tmp/scupdate}
SETUP=${HAASMESH_SC_SETUP:-ash haasmesh/script/setupnode.sh}

die() { echo "updatehaasmesh: $*" >&2; rm -rf "$W" "$ROOT/hm.new"; exit 1; }
isver() { case "$1" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) return 0;; *) return 1;; esac; }

[ -s "$PUBKEY" ] && ! grep -q CHANGE_ME "$PUBKEY" || die "no signing key at $PUBKEY: this node cannot check a scripts release"
command -v usign >/dev/null 2>&1 || die "usign is not installed"
case "$BASE" in https:*) . /root/script/pkg.sh; pkg_ensure wget-ssl ca-bundle;; esac   # TLS is verified; no --no-check-certificate

rm -rf "$W"; mkdir -p "$W" || die "cannot create $W"
get() { wget -q -O "$W/$1" "$BASE/$1" || die "download failed: $BASE/$1"; }
get scripts.sha256sums
get scripts.sha256sums.sig
usign -V -q -m "$W/scripts.sha256sums" -p "$PUBKEY" -x "$W/scripts.sha256sums.sig" || die "BAD SIGNATURE on the scripts release, refusing to continue"
verify() {
  want=$(awk -v f="$1" '{n=$2; sub(/^\*/,"",n)} n==f {print $1}' "$W/scripts.sha256sums")
  [ -n "$want" ] || die "$1 is not in the signed checksum list"
  have=$(sha256sum "$W/$1" | cut -d' ' -f1)
  [ "$want" = "$have" ] || die "checksum mismatch for $1"
}
get scripts-version.txt; verify scripts-version.txt
new=$(cat "$W/scripts-version.txt")
isver "$new" || die "release version '$new' is not a 12-digit timestamp"
cur=$(cat "$VERFILE" 2>/dev/null); isver "$cur" || cur=000000000000
fw=$(cat "$FWVER" 2>/dev/null); isver "$fw" || fw=000000000000
[ "$fw" \> "$cur" ] && cur=$fw
if ! [ "$new" \> "$cur" ]; then echo "No new scripts (release $new, installed $cur)"; rm -rf "$W"; exit 0; fi

get haasmesh-scripts.tar.gz; verify haasmesh-scripts.tar.gz
cd "$ROOT" || die "cannot enter $ROOT"
rm -rf hm.new; mkdir hm.new || die "cannot create $ROOT/hm.new"
tar -xzf "$W/haasmesh-scripts.tar.gz" -C hm.new || die "the archive does not unpack"
# only replace the working copy once the new one is known to be complete
[ -f hm.new/haasmesh/script/setupnode.sh ] || die "unexpected archive layout"
rm -rf haasmesh.old
[ -d haasmesh ] && mv haasmesh haasmesh.old
mv hm.new/haasmesh haasmesh || { echo "could not install the new copy, restoring the old one"; [ -d haasmesh.old ] && mv haasmesh.old haasmesh; die "install failed"; }
rm -rf haasmesh.old hm.new "$W"
echo "Installed scripts release $new"
$SETUP
mkdir -p "$(dirname "$VERFILE")"; echo "$new" > "$VERFILE"
cd - >/dev/null
