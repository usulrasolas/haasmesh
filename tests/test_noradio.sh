# Scripts that assume a radio must do nothing, quietly, on a node without one (the R4S)
. "$(dirname "$0")/lib.sh"
SC="$REPO/script"
LOG="$TMP/calls.log"; export LOG
RADIO=0; MESH=0; export RADIO MESH
# stub uci: "show wireless" lists a radio only when RADIO=1; every call is logged
mkstub "$TMP/bin" uci 'echo "uci $*" >> "$LOG"
case "$*" in
  *"show wireless"*) [ "$RADIO" = 1 ] && echo "wireless.radio0=wifi-device"; exit 0;;
  "get wireless.ap_2g_1.ssid") [ "$RADIO" = 1 ] && { echo MySsid; exit 0; }; echo "uci: Entry not found" >&2; exit 1;;
  "get wireless.mesh0.mesh_id") [ "$MESH" = 1 ] && { echo MyMesh; exit 0; }; echo "uci: Entry not found" >&2; exit 1;;
  "-q get wireless.mesh0") [ "$MESH" = 1 ] || exit 1;;
esac; exit 0'
mkstub "$TMP/bin" wifi 'echo "wifi $*" >> "$LOG"'
# stub ssh: logs; answers the two "what is the name" questions as a radio node would (nothing when SSH_EMPTY=1)
mkstub "$TMP/bin" ssh 'echo "ssh $*" >> "$LOG"
case "$*" in *"uci get wireless.ap_2g_1.ssid"*) [ -n "$SSH_EMPTY" ] || echo FarmWifi;; *"uci get wireless.mesh0.mesh_id"*) [ -n "$SSH_EMPTY" ] || echo FarmMesh;; esac'
mkstub "$TMP/bin" sleep 'exit 0'
# the scripts ask these helpers who they are; make this host "just a node" or "the hub" on demand
S2="$TMP/script"; cp -r "$SC" "$S2"
printf 'echo "$FAKE_IP"\n' > "$S2/myip.sh"; printf 'echo 192.168.2.1; echo 192.168.2.2\n' > "$S2/nodes.sh"
run() { : > "$LOG"; sh "$S2/$@" > "$TMP/out" 2> "$TMP/err"; }

check "hasradio.sh says no without a wifi-device" sh -c "RADIO=0 sh '$S2/hasradio.sh'; test \$? -eq 1"
check "hasradio.sh says yes with a wifi-device"   env RADIO=1 sh "$S2/hasradio.sh"

export FAKE_IP=192.168.2.7
# On a node without a radio these two feed the monitor tab's name fields, and whatever is in the field is
# pushed to every node when the owner changes only the password. So they must print the REAL name.
export SSH_EMPTY=
RADIO=0; check "getapssid.sh exits 0 without a radio" run getapssid.sh
check  "getapssid.sh without a radio prints the name a radio node uses" grep -qx FarmWifi "$TMP/out"
RADIO=0; check "getmeshname.sh exits 0 without a radio" run getmeshname.sh
check  "getmeshname.sh without a radio prints the mesh name a radio node uses" grep -qx FarmMesh "$TMP/out"
SSH_EMPTY=1
RADIO=0; run getapssid.sh;   check "getapssid.sh falls back to the built-in name when no node answers" grep -qx HaasMeshWifi "$TMP/out"
RADIO=0; run getmeshname.sh; check "getmeshname.sh falls back to HaasMesh when no node answers" grep -qx HaasMesh "$TMP/out"
for s in getapssid.sh getmeshname.sh; do RADIO=0; run $s; refute "$s never prints a placeholder such as 'no radio'" grep -qi "no radio" "$TMP/out"; refute "$s prints no error" test -s "$TMP/err"; done
SSH_EMPTY=
RADIO=1; run getapssid.sh;  check "getapssid.sh still prints the SSID with a radio" grep -qx MySsid "$TMP/out"
RADIO=1; MESH=1; run getmeshname.sh; check "getmeshname.sh still prints the mesh name on a mesh node" grep -qx MyMesh "$TMP/out"
RADIO=1; MESH=0; run getmeshname.sh; check "getmeshname.sh on a radio node without a mesh interface asks a mesh node" grep -qx FarmMesh "$TMP/out"
refute "getmeshname.sh without a mesh interface prints no error" test -s "$TMP/err"; MESH=0

for s in "setapssidpw.sh NewSsid password123" "setmeshssidpw.sh NewMesh password123" "splitwifi.sh" "gobacktostatic.sh"; do
  RADIO=0; run $s; rc=$?
  # gobacktostatic.sh ends by calling /etc/init.d/network, which only exists on a node
  [ "${s%% *}" = gobacktostatic.sh ] || check "${s%% *} (node, no radio) exits 0" test $rc -eq 0
  refute "${s%% *} (node, no radio) sets no wireless option" grep -qE "uci (-q )?set wireless" "$LOG"
  refute "${s%% *} (node, no radio) does not restart wifi" grep -q "^wifi" "$LOG"
done
RADIO=1; run setapssidpw.sh NewSsid password123
check "setapssidpw.sh (node, radio) still sets the SSID" grep -qxF "uci -q set wireless.ap_2g_1.ssid=NewSsid" "$LOG"
check "setapssidpw.sh (node, radio) still restarts wifi" grep -q "^wifi" "$LOG"
RADIO=1; MESH=0; check "setmeshssidpw.sh on a node without a mesh interface exits 0" run setmeshssidpw.sh NewMesh password123
refute "setmeshssidpw.sh on a node without a mesh interface sets nothing" grep -qE "uci (-q )?set wireless" "$LOG"
refute "setmeshssidpw.sh on a node without a mesh interface prints no error" test -s "$TMP/err"
refute "setmeshssidpw.sh on a node without a mesh interface does not restart wifi" grep -q "^wifi" "$LOG"
RADIO=1; MESH=1; run setmeshssidpw.sh NewMesh password123; MESH=0
check "setmeshssidpw.sh (mesh node) still sets the mesh id" grep -qxF "uci set wireless.mesh0.mesh_id=NewMesh" "$LOG"
RADIO=1; run gobacktostatic.sh
check "gobacktostatic.sh (radio) still resets the SSID" grep -qF "uci -q set wireless.ap_2g_1.ssid=HaasMeshNewNode" "$LOG"
check "gobacktostatic.sh still sets the new-node address" grep -qF "uci set network.lan.ipaddr=192.168.2.19" "$LOG"

# hub branch: the command sent to every node (the hub itself included) starts with the guard
export FAKE_IP=192.168.2.1
RADIO=0; run setapssidpw.sh NewSsid password123
check "setapssidpw.sh (hub) guards the remote command" grep -q "^ssh -o BatchMode=yes -o ConnectTimeout=8 192.168.2.2 if \[ -x /root/script/hasradio.sh \] && ! /root/script/hasradio.sh; then exit 0; fi; for s in ap_2g_1 ap_5g_1 ap_5g_2; do uci -q get wireless" "$LOG"
check "setapssidpw.sh (hub) reaches the hub itself too" grep -q "^ssh -o BatchMode=yes -o ConnectTimeout=8 192.168.2.1 if \[ -x /root/script/hasradio.sh \] && ! /root/script/hasradio.sh; then exit 0; fi; " "$LOG"
RADIO=0; run setmeshssidpw.sh NewMesh password123
check "setmeshssidpw.sh (hub) skips nodes without a mesh interface" grep -q "^ssh -o BatchMode=yes -o ConnectTimeout=8 192.168.2.2 if \[ -x /root/script/hasmesh.sh \] && ! /root/script/hasmesh.sh; then exit 0; fi; uci -q get wireless.mesh0 >/dev/null || exit 0; uci set wireless.mesh0.mesh_id=" "$LOG"
check  "hasmesh.sh says yes with a mesh interface" env MESH=1 sh "$S2/hasmesh.sh"
refute "hasmesh.sh says no without one" env MESH=0 sh "$S2/hasmesh.sh"
refute "AP name commands print no error for a 5 GHz AP section a device lacks" grep -q "uci set wireless.ap_5g" "$SC/setapssidpw.sh" "$SC/lookforparent.sh" "$SC/gobacktostatic.sh" "$SC/splitwifi.sh"

# a name field that is empty or holds a placeholder must never be pushed to the nodes
for bad in "" "no radio"; do
  RADIO=1; export FAKE_IP=192.168.2.1
  refute "setapssidpw.sh refuses the name '$bad'" run setapssidpw.sh "$bad" password123
  refute "setapssidpw.sh with the name '$bad' contacts no node" grep -q "^ssh" "$LOG"
  refute "setmeshssidpw.sh refuses the name '$bad'" run setmeshssidpw.sh "$bad" password123
  refute "setmeshssidpw.sh with the name '$bad' contacts no node" grep -q "^ssh" "$LOG"
done
refute "setpasswds.sh no longer overwrites a node's authorized_keys" grep -q "tee /etc/dropbear/authorized_keys" "$SC/setpasswds.sh"
check  "setpasswds.sh adds the hub key to a node's authorized_keys" grep -q ">> /etc/dropbear/authorized_keys" "$SC/setpasswds.sh"
check  "alfredinfo.sh only calls iwinfo where it exists" grep -q "command -v iwinfo" "$SC/alfredinfo.sh"

# a node still on older scripts (no hasradio.sh yet) must get the change, not be skipped silently
check  "the remote guard only skips a node that has hasradio.sh and no radio" grep -q '\[ -x /root/script/hasradio.sh \] && ! /root/script/hasradio.sh' "$SC/setapssidpw.sh"

# flashled.sh against a fake /sys
fakesys() { R="$TMP/sys.$1"; rm -rf "$R"; mkdir -p "$R/sys/firmware/devicetree/base" "$R/sys/class/leds/$3"; printf '%s' "$2" > "$R/sys/firmware/devicetree/base/model"; echo default-on > "$R/sys/class/leds/$3/trigger"; echo 1 > "$R/sys/class/leds/$3/brightness"; }
fakesys r4s "FriendlyElec NanoPi R4S" "red:power"
check "flashled.sh runs on the R4S" env HAASMESH_SYSROOT="$R" sh "$S2/flashled.sh" 0
check "flashled.sh R4S took over the power LED" grep -qx none "$R/sys/class/leds/red:power/trigger"
check "flashled.sh R4S leaves the power LED on" grep -qx 1 "$R/sys/class/leds/red:power/brightness"
fakesys ew72 "COMFAST CF-EW72" "blue:wlan"
check "flashled.sh still runs on a CF-EW72" env HAASMESH_SYSROOT="$R" sh "$S2/flashled.sh" 0
check "flashled.sh CF-EW72 ends with the LED off, as before" grep -qx 0 "$R/sys/class/leds/blue:wlan/brightness"
fakesys unk "Some Unknown Board" "x"
check "flashled.sh exits 0 on an unknown model" env HAASMESH_SYSROOT="$R" sh "$S2/flashled.sh" 0
env HAASMESH_SYSROOT="$R" sh "$S2/flashled.sh" 0 > "$TMP/out" 2> "$TMP/err"
check "flashled.sh says so on an unknown model" grep -qi "no led" "$TMP/out"
refute "flashled.sh writes no error on an unknown model" test -s "$TMP/err"
# ---- the hub must never be turned into a fresh node
G="$TMP/gb"; mkdir -p "$G"; cp "$REPO/script/gobacktostatic.sh" "$REPO/script/hasradio.sh" "$G/"; printf 'echo 192.168.2.1\n' > "$G/myip.sh"
: > "$LOG"; sh "$G/gobacktostatic.sh" > "$TMP/out" 2>&1
refute "gobacktostatic.sh on the hub changes nothing (it would take the gateway off 192.168.2.1)" grep -q "ipaddr" "$LOG"
check  "the monitor tab's reset warning says what a reset costs" grep -q "the hub loses its keys" "$REPO/monitor_tab.htm"
finish
