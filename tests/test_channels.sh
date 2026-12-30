# Channel plan: radio roles per build name, and channel assignment from the node number
. "$(dirname "$0")/lib.sh"
C="$REPO/etc/config"
for d in rt3200 rt3200mesh luma lumamesh ew72 ea8300; do dump "$C/wireless_$d" > "$TMP/w.$d" 2>/dev/null; done
has() { check "wireless_$1: $2" grep -qxF "$2" "$TMP/w.$1"; }
hasnot() { refute "wireless_$1 has no $2" grep -q "^$2" "$TMP/w.$1"; }

# every radio device: 2.4 GHz at 20 MHz, clients on it
for d in rt3200 rt3200mesh luma lumamesh ew72 ea8300; do has $d "radio0.band=2g"; has $d "radio0.htmode=HT20"; has $d "ap_2g_1.device=radio0"; has $d "ap_2g_1.encryption=psk2"; done
# mesh radios: channel 149 at 40 MHz, and they agree on everything peers must share
for d in rt3200mesh lumamesh ew72 ea8300; do
  has $d "radio1.channel=149"; has $d "mesh0.device=radio1"; has $d "mesh0.mode=mesh"; has $d "mesh0.mesh_id=HaasMesh"
  has $d "mesh0.encryption=sae"; has $d "mesh0.key=__MESH_KEY__"; has $d "mesh0.mesh_fwding=0"; has $d "mesh0.network=bat_mesh0"; has $d "mesh0.ifname=mesh0"
done
has ew72 "radio1.htmode=VHT40"; has ea8300 "radio1.htmode=VHT40"; has rt3200mesh "radio1.htmode=HE40"; has lumamesh "radio1.htmode=VHT40"
# dedicated mesh radios carry no clients
hasnot ew72 "ap_5g_1\\."; hasnot ea8300 "ap_5g_1\\."
# EA8300 lower radio: clients, fixed non-radar channel inside its hardware range
has ea8300 "ap_5g_2.device=radio2"; has ea8300 "radio2.channel=36"; has ea8300 "radio2.htmode=VHT80"
# the server/mud-room RT3200 keeps mesh + clients on one radio
has rt3200mesh "ap_5g_1.device=radio1"
# the Luma with no backhaul cable (master bedroom) must mesh, or it can never join
has lumamesh "ap_5g_1.device=radio1"; has lumamesh "ap_5g_1.encryption=psk2"; has lumamesh "radio1.path=platform/soc/a800000.wifi"
# wired house nodes: no mesh, 5 GHz clients at 40 MHz on a plan channel
for d in rt3200 luma; do hasnot $d "mesh0\\."; has $d "ap_5g_1.device=radio1"; has $d "radio1.channel=36"; done
has rt3200 "radio1.htmode=HE40"; has luma "radio1.htmode=VHT40"
for d in rt3200 rt3200mesh luma lumamesh ew72 ea8300; do refute "wireless_$d leaves no channel on automatic" grep -q "channel=auto" "$TMP/w.$d"; check "wireless_$d sets the US regulatory domain on every radio" sh -c "test \$(grep -c '^radio[0-9]\\.country=US' '$TMP/w.$d') -eq \$(grep -c '^radio[0-9]\\.band=' '$TMP/w.$d')"; done

# ---- build names
mkstub "$TMP/bin" make 'exit 0'
export HAASMESH_VERSION=202612300000 HAASMESH_ALLOW_NO_ROOT_PW=1 HAASMESH_SKIP_LUCI_PIN=1
H="$TMP/home"; mkdir -p "$H"; printf "MESH_KEY='test-mesh-key-1'\nAP_KEY='test-ap-key-12'\n" > "$H/.haasmesh-secrets"
run() { t=$1; shift; (cd "$t" && HOME="$H" sh haasmesh/script/setupnodebuild.sh "$@" >"$t/out.log" 2>&1); }
t=$(fake_tree)
check  "rt3200mesh builds" run "$t" rt3200mesh
check  "rt3200mesh image keeps the mesh interface" grep -q "config wifi-iface 'mesh0'" "$t/files/etc/config/wireless"
check  "rt3200mesh uses the RT3200 hardware profile" grep -qx "CONFIG_TARGET_mediatek_mt7622_DEVICE_linksys_e8450-ubi=y" "$t/.config"
check  "rt3200mesh uses the RT3200 port layout" grep -q "lan3" "$t/files/etc/config/network"
refute "rt3200mesh has no re-channel plan (its 5 GHz radio is the mesh)" test -e "$t/files/etc/haasmesh/chanplan5"
check  "rt3200mesh gets its mesh key filled in" grep -q "test-mesh-key-1" "$t/files/etc/config/wireless"
refute "rt3200mesh --publish is refused (one release image per board)" run "$t" --publish rt3200mesh
check  "the refusal points at --publish rt3200" grep -q "publish rt3200" "$t/out.log"
t=$(fake_tree)
check  "lumamesh builds" run "$t" lumamesh
check  "lumamesh image keeps the mesh interface" grep -q "config wifi-iface 'mesh0'" "$t/files/etc/config/wireless"
check  "lumamesh uses the Luma hardware profile" grep -qx "CONFIG_TARGET_ipq40xx_generic_DEVICE_luma_wrtq-329acn=y" "$t/.config"
check  "lumamesh keeps the Luma's LED tool" grep -qx "CONFIG_PACKAGE_i2c-tools=y" "$t/.config"
refute "lumamesh has no re-channel plan" test -e "$t/files/etc/haasmesh/chanplan5"
check  "lumamesh gets its mesh key filled in" grep -q "test-mesh-key-1" "$t/files/etc/config/wireless"
refute "lumamesh --publish is refused" run "$t" --publish lumamesh
check  "the refusal points at --publish luma" grep -q "publish luma" "$t/out.log"
for d in rt3200 luma; do
  t=$(fake_tree); check "$d builds" run "$t" $d
  refute "$d image has no mesh interface" grep -q "mode 'mesh'" "$t/files/etc/config/wireless"
  check  "$d image names radio1 as its re-channel radio" sh -c "test \"\$(cat '$t/files/etc/haasmesh/chanplan5')\" = radio1"
done
for d in ew72 ea8300; do t=$(fake_tree); run "$t" $d; refute "$d has no re-channel plan" test -e "$t/files/etc/haasmesh/chanplan5"; done

# ---- setchannels.sh
S="$REPO/script/setchannels.sh"
LOG="$TMP/uci.log"; export LOG HASR0 R0BAND MESHDEV
# stub uci: radio0 exists when HASR0 is set, its band is R0BAND (default 2g); mesh0 sits on radio MESHDEV (none when empty)
mkstub "$TMP/bin" uci 'echo "$*" >> "$LOG"; case "$*" in
  "-q get wireless.radio0") [ -n "$HASR0" ] || exit 1;;
  "-q get wireless.radio0.band") [ -n "$HASR0" ] || exit 1; echo "${R0BAND:-2g}";;
  "-q get wireless.mesh0.device") [ -n "$MESHDEV" ] || exit 1; echo "$MESHDEV";;
esac; exit 0'
mkstub "$TMP/bin" wifi 'echo "wifi $*" >> "$LOG"'
P1="$TMP/plan"; mkdir -p "$P1"; echo radio1 > "$P1/chanplan5"; P0="$TMP/noplan"; mkdir -p "$P0"
sc() { d=$1; shift; : > "$LOG"; HAASMESH_PRESET_DIR="$d" sh "$S" "$@" > "$TMP/out" 2>&1; }
HASR0=1
for n in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17; do
  case $((n % 3)) in 0) w24=1; w5=36;; 1) w24=6; w5=44;; 2) w24=11; w5=157;; esac
  sc "$P1" auto $n --no-reload
  check "node $n: 2.4 GHz channel $w24" grep -qxF "set wireless.radio0.channel=$w24" "$LOG"
  check "node $n: 5 GHz client channel $w5" grep -qxF "set wireless.radio1.channel=$w5" "$LOG"
done
sc "$P0" auto 5 --no-reload
check  "a device with a fixed 5 GHz plan still gets its 2.4 GHz channel" grep -qxF "set wireless.radio0.channel=11" "$LOG"
refute "a device with a fixed 5 GHz plan gets no 5 GHz change (EA8300 lower radio never sees 157)" grep -q "set wireless.radio[12]" "$LOG"
check  "--no-reload does not restart Wi-Fi" sh -c "! grep -q '^wifi' '$LOG'"
sc "$P1" 44 6
check  "manual: 5 GHz channel set" grep -qxF "set wireless.radio1.channel=44" "$LOG"
check  "manual: 2.4 GHz channel set" grep -qxF "set wireless.radio0.channel=6" "$LOG"
check  "manual: changes are committed" grep -qx "commit wireless" "$LOG"
check  "manual: Wi-Fi is reloaded" grep -q "^wifi" "$LOG"
sc "$P1" - 11 --no-reload
refute "manual: '-' leaves 5 GHz alone" grep -q "radio1" "$LOG"
refute "a 5 GHz channel on a fixed-plan device is refused" sc "$P0" 44 -
refute "the refusal writes nothing" grep -q "^set " "$LOG"
check  "2.4 GHz alone works on a fixed-plan device" sc "$P0" - 1 --no-reload
# The release image for a board carries chanplan5 even onto the rt3200mesh unit (config kept, image files replaced).
# A radio that carries the mesh must never be re-channelled, whatever the plan file says.
MESHDEV=radio1
sc "$P1" auto 5 --no-reload
refute "auto never moves a 5 GHz radio that carries the mesh" grep -q "set wireless.radio1" "$LOG"
check  "auto still sets 2.4 GHz on such a unit" grep -qxF "set wireless.radio0.channel=11" "$LOG"
refute "a manual 5 GHz channel on a mesh radio is refused" sc "$P1" 157 -
refute "that refusal writes nothing" grep -q "^set " "$LOG"
MESHDEV=radio2; sc "$P1" auto 5 --no-reload
check  "a mesh on another radio does not block the planned one" grep -qxF "set wireless.radio1.channel=157" "$LOG"
MESHDEV=
# radio0 is only given a 2.4 GHz channel when it is the 2.4 GHz radio
R0BAND=5g; sc "$P1" auto 4 --no-reload
refute "a 5 GHz radio0 (unmaintained devices) is not given a 2.4 GHz channel" grep -q "set wireless.radio0" "$LOG"
R0BAND=
for bad in "149 -" "153 -" "165 -"; do
  refute "client channel '$bad' is refused (mesh channel, or no legal 40 MHz pair)" sc "$P1" $bad
  refute "'$bad' writes nothing" grep -q "^set " "$LOG"
done
sc "$P1" auto 08 --no-reload; check "a leading zero is refused with the usage text, not a shell error" grep -q "usage" "$TMP/out"
for bad in "52 1" "36 12" "abc 1" "36 0" "auto" "auto x" "auto 0" "auto 18" "auto 08" ""; do
  refute "bad arguments '$bad' are refused" sc "$P1" $bad
  refute "bad arguments '$bad' write nothing" grep -q "^set " "$LOG"
done
check  "lookforparent.sh assigns channels when a node joins" grep -q 'setchannels.sh auto' "$REPO/script/lookforparent.sh"
finish
