# signrelease.sh + updatefirmware.sh end to end: each board installs only its own image
. "$(dirname "$0")/lib.sh"
# real usign: from PATH, $HAASMESH_USIGN, or built once from the OpenWrt source
if ! command -v usign >/dev/null 2>&1; then
  U=${HAASMESH_USIGN:-${TMPDIR:-/tmp}/haasmesh-usign/usign}
  if [ ! -x "$U" ]; then
    d=$(dirname "$U"); rm -rf "$d"
    git clone -q https://github.com/openwrt/usign.git "$d" && (cd "$d" && cmake . >/dev/null 2>&1 && make >/dev/null 2>&1)
  fi
  [ -x "$U" ] || { echo "FAIL - usign not available and could not be built (needs git, cmake, a C compiler)"; exit 1; }
  PATH="$(dirname "$U"):$PATH"; export PATH
fi
SU="$TMP/sysupgrade.log"; export SU
mkstub "$TMP/bin" sysupgrade 'echo "sysupgrade $*" >> "$SU"; exit 0'
# Under BusyBox ash, applets (wget, sleep, ...) win over PATH stubs, exactly as on a node. So the
# release is served by a real local web server and fetched by the real wget.
unset http_proxy HTTP_PROXY https_proxy HTTPS_PROXY
PORT=$((20000 + $$ % 20000))

mkdir -p "$TMP/key" "$TMP/work"; cd "$TMP/work"
usign -G -c test -s "$TMP/key/sec" -p "$TMP/key/pub" >/dev/null 2>&1
R4S=openwrt-25.12.7-release-rockchip-armv8-friendlyarm_nanopi-r4s-squashfs-sysupgrade.img.gz
R4SE=openwrt-25.12.7-release-rockchip-armv8-friendlyarm_nanopi-r4s-enterprise-squashfs-sysupgrade.img.gz
RT=openwrt-25.12.7-release-mediatek-mt7622-linksys_e8450-ubi-squashfs-sysupgrade.itb
echo r4s > $R4S; echo r4se > $R4SE; echo rt > $RT; echo 202612300600 > ver.txt
check "signrelease.sh packs the R4S, its enterprise twin and an RT3200 image" env HAASMESH_PUBKEY="$TMP/key/pub" sh "$REPO/script/signrelease.sh" "$TMP/key/sec" ver.txt $R4S $R4SE $RT
if command -v busybox >/dev/null 2>&1; then busybox httpd -f -p 127.0.0.1:$PORT -h "$TMP/work/release" &
else (cd "$TMP/work/release" && exec python3 -m http.server --bind 127.0.0.1 $PORT >/dev/null 2>&1) & fi
HTTPD=$!; trap 'kill $HTTPD 2>/dev/null; rm -rf "$TMP"' EXIT
i=0; until wget -q -O /dev/null "http://127.0.0.1:$PORT/version.txt" 2>/dev/null || [ $i -ge 50 ]; do i=$((i+1)); sleep 0.1; done

update() { # update <board>: runs the updater as that board with an older version installed. The flash itself
  # happens 30 s later in the background; the tests check the dry run and the announcement.
  n=$((${n:-0}+1)); : > "$SU"; echo "$1" > "$TMP/board"; echo 202601010000 > "$TMP/ver"
  HAASMESH_FW_BASE=http://127.0.0.1:$PORT HAASMESH_FW_PUBKEY="$TMP/key/pub" HAASMESH_FW_VERFILE="$TMP/ver" HAASMESH_FW_BOARDFILE="$TMP/board" \
  HAASMESH_FW_WORKDIR="$TMP/fw$n" HAASMESH_FW_LOCK="$TMP/lock$n" HAASMESH_FW_MINFREE_KB=0 sh "$REPO/script/updatefirmware.sh" > "$TMP/out" 2> "$TMP/err"
}
check  "board friendlyarm,nanopi-r4s updates" update friendlyarm,nanopi-r4s
check  "it dry-runs its own image" grep -qxF "sysupgrade -T $R4S" "$SU"
check  "it schedules the flash of its own image" grep -q "sysupgrade -v $R4S in 30 seconds" "$TMP/out"
refute "it never touches the enterprise image" grep -q "enterprise" "$SU"
check  "board friendlyarm,nanopi-r4s-enterprise updates" update friendlyarm,nanopi-r4s-enterprise
check  "the enterprise board dry-runs the enterprise image" grep -qxF "sysupgrade -T $R4SE" "$SU"
refute "the enterprise board never touches the plain image" grep -q -- "-r4s-squashfs" "$SU"
update linksys,e8450-ubi; check "the RT3200 dry-runs its own image" grep -qxF "sysupgrade -T $RT" "$SU"
refute "FriendlyWrt's board name (friendlyelec,...) is refused" update friendlyelec,nanopi-r4s
check  "the refusal says there is no image for the board" grep -q "no image for board" "$TMP/err"
refute "nothing is flashed for a refused board" test -s "$SU"

# ---- the checks that make an update trustworthy (each must be able to fail: see the mutation notes in the PR)
REL="$TMP/work/release"; cp -r "$REL" "$TMP/rel.orig"
restore() { rm -rf "$REL"/*; cp "$TMP/rel.orig"/* "$REL"/; }
update_as() { # update_as <installed version> <public key file> : board is the R4S
  n=$((${n:-0}+1)); : > "$SU"; echo friendlyarm,nanopi-r4s > "$TMP/board"; echo "$1" > "$TMP/ver"
  HAASMESH_FW_BASE=http://127.0.0.1:$PORT HAASMESH_FW_PUBKEY="$2" HAASMESH_FW_VERFILE="$TMP/ver" HAASMESH_FW_BOARDFILE="$TMP/board" \
  HAASMESH_FW_WORKDIR="$TMP/fw$n" HAASMESH_FW_LOCK="$TMP/lock$n" HAASMESH_FW_MINFREE_KB=0 sh "$REPO/script/updatefirmware.sh" > "$TMP/out" 2> "$TMP/err"
}
check  "baseline: an older installed version updates" update_as 202601010000 "$TMP/key/pub"
check  "baseline: the flash keeps the node's configuration (no -n)" sh -c "grep -q 'sysupgrade -T' '$SU' && ! grep -qE 'sysupgrade .*-n( |\$)' '$SU'"
refute "the scheduled flash command keeps the configuration too" grep -qE "sysupgrade[^|;]*[[:space:]]-n" "$REPO/script/updatefirmware.sh"
update_as 202612300600 "$TMP/key/pub"
check  "the same version is not installed again" grep -q "No new firmware" "$TMP/out"
refute "nothing is flashed for the same version" test -s "$SU"
update_as 202612310000 "$TMP/key/pub"
refute "a release older than the installed one is not flashed (no downgrade or replay)" test -s "$SU"
usign -G -s "$TMP/key/sec2" -p "$TMP/key/pub2" >/dev/null 2>&1
refute "a release signed with a different key is refused" update_as 202601010000 "$TMP/key/pub2"
check  "the refusal says the signature is bad" grep -q "BAD SIGNATURE" "$TMP/err"
refute "nothing is flashed with a bad signature" test -s "$SU"
echo tampered >> "$REL/$R4S"
refute "an image changed after signing is refused" update_as 202601010000 "$TMP/key/pub"
check  "the refusal says the checksum does not match" grep -q "checksum mismatch" "$TMP/err"
refute "nothing is flashed from a tampered image" test -s "$SU"
restore; echo "0000000000000000000000000000000000000000000000000000000000000000  $R4S" >> "$REL/sha256sums"
refute "a changed checksum list is refused" update_as 202601010000 "$TMP/key/pub"
refute "nothing is flashed from a changed list" test -s "$SU"
restore; echo CHANGE_ME > "$TMP/key/placeholder"
refute "the placeholder signing key refuses every update" update_as 202601010000 "$TMP/key/placeholder"
restore

# ---- what must survive a firmware update on the hub
for f in /root/.ssh/id_rsa /root/.ssh/id_rsa.pub /root/.ssh/known_hosts /www/allnodes.txt; do check "sysupgrade keeps $f" grep -qx "$f" "$REPO/keep.d/ssh"; done

# ---- the join page needs no login: it may only ever add a node address 192.168.2.2 to .17
W2="$TMP/www2"; mkdir -p "$W2" "$TMP/s2"; printf 'echo 192.168.2.1\n' > "$TMP/s2/myip.sh"; printf 'exit 0\n' > "$TMP/s2/arpflush.sh"
cgi() { QUERY_STRING="newhaasnodeip=$1&extra=0" HAASMESH_WWW="$W2" HAASMESH_SCRIPTS="$TMP/s2" sh "$REPO/newhaasnode" > "$TMP/out" 2>&1; }
: > "$W2/allnodes.txt"; cgi 192.168.2.5; check "the join page registers a node address" grep -qx 192.168.2.5 "$W2/allnodes.txt"
cgi 192.168.2.5; check "registering twice adds one line" test "$(grep -c . "$W2/allnodes.txt")" = 1
for bad in 192.168.2.1 192.168.2.19 192.168.2.18 192.168.2.200 192.168.2.999 '192.168.2.5;id' '192.168.2.<b>' 10.0.0.5 ''; do
  cgi "$bad"; check "the join page refuses '$bad'" test "$(grep -c . "$W2/allnodes.txt")" = 1
done

# ---- two-step update: stage (download, verify, dry run), then flash what was staged
stage() { n=$((${n:-0}+1)); : > "$SU"; rmdir "$TMP/lockstage" 2>/dev/null;   # on a node the lock ends with the reboot
  echo friendlyarm,nanopi-r4s > "$TMP/board"; echo "$1" > "$TMP/ver"
  HAASMESH_FW_MODE=$2 HAASMESH_FW_BASE=http://127.0.0.1:$PORT HAASMESH_FW_PUBKEY="$TMP/key/pub" HAASMESH_FW_VERFILE="$TMP/ver" HAASMESH_FW_BOARDFILE="$TMP/board" \
  HAASMESH_FW_WORKDIR="$TMP/fwstage" HAASMESH_FW_LOCK="$TMP/lockstage" HAASMESH_FW_MINFREE_KB=0 sh "$REPO/script/updatefirmware.sh" > "$TMP/out" 2> "$TMP/err"; }
check  "stage mode downloads and verifies" stage 202601010000 stage
check  "it reports STAGED with the version" grep -qx "STAGED 202612300600" "$TMP/out"
check  "stage mode only dry-runs" sh -c "grep -q 'sysupgrade -T' '$SU' && ! grep -q 'sysupgrade -v' '$SU'"
refute "stage mode schedules no flash" grep -q "Upgrading" "$TMP/out"
echo tampered >> "$TMP/fwstage/$R4S"
refute "flash mode refuses a staged image that changed" stage 202601010000 flash
check  "a fresh stage after that works" stage 202601010000 stage
check  "flash mode flashes what was staged" stage 202601010000 flash
check  "and announces it" grep -q "Upgrading to 202612300600" "$TMP/out"
rm -rf "$TMP/fwstage"
check  "flash mode with nothing staged does nothing" stage 202601010000 flash
check  "and says so" grep -q "nothing staged" "$TMP/out"
stage 202612300600 stage
check  "stage mode on an up-to-date node says so and stages nothing" sh -c "grep -q 'No new firmware' '$TMP/out' && ! test -e '$TMP/fwstage/.staged'"
finish
