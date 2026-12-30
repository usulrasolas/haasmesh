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
finish
