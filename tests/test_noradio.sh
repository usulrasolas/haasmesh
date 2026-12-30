# Scripts that assume a radio must do nothing, quietly, on a node without one (the R4S)
. "$(dirname "$0")/lib.sh"
SC="$REPO/script"
LOG="$TMP/calls.log"; export LOG
RADIO=0; export RADIO
# stub uci: "show wireless" lists a radio only when RADIO=1; every call is logged
mkstub "$TMP/bin" uci 'echo "uci $*" >> "$LOG"
case "$*" in
  *"show wireless"*) [ "$RADIO" = 1 ] && echo "wireless.radio0=wifi-device"; exit 0;;
  "get wireless.ap_2g_1.ssid") [ "$RADIO" = 1 ] && { echo MySsid; exit 0; }; echo "uci: Entry not found" >&2; exit 1;;
  "get wireless.mesh0.mesh_id") [ "$RADIO" = 1 ] && { echo MyMesh; exit 0; }; echo "uci: Entry not found" >&2; exit 1;;
esac; exit 0'
mkstub "$TMP/bin" wifi 'echo "wifi $*" >> "$LOG"'
mkstub "$TMP/bin" ssh 'echo "ssh $*" >> "$LOG"'
mkstub "$TMP/bin" sleep 'exit 0'
# the scripts ask these helpers who they are; make this host "just a node" or "the hub" on demand
S2="$TMP/script"; cp -r "$SC" "$S2"
printf 'echo "$FAKE_IP"\n' > "$S2/myip.sh"; printf 'echo 192.168.2.1; echo 192.168.2.2\n' > "$S2/nodes.sh"
run() { : > "$LOG"; sh "$S2/$@" > "$TMP/out" 2> "$TMP/err"; }

check "hasradio.sh says no without a wifi-device" sh -c "RADIO=0 sh '$S2/hasradio.sh'; test \$? -eq 1"
check "hasradio.sh says yes with a wifi-device"   env RADIO=1 sh "$S2/hasradio.sh"

export FAKE_IP=192.168.2.7
for s in getapssid.sh getmeshname.sh; do
  RADIO=0; check "$s exits 0 without a radio" run $s
  check "$s prints 'no radio'" grep -qx "no radio" "$TMP/out"
  refute "$s prints no uci error" test -s "$TMP/err"
done
RADIO=1; run getapssid.sh;  check "getapssid.sh still prints the SSID with a radio" grep -qx MySsid "$TMP/out"
RADIO=1; run getmeshname.sh; check "getmeshname.sh still prints the mesh name with a radio" grep -qx MyMesh "$TMP/out"

for s in "setapssidpw.sh NewSsid password123" "setmeshssidpw.sh NewMesh password123" "splitwifi.sh" "gobacktostatic.sh"; do
  RADIO=0; run $s; rc=$?
  # gobacktostatic.sh ends by calling /etc/init.d/network, which only exists on a node
  [ "${s%% *}" = gobacktostatic.sh ] || check "${s%% *} (node, no radio) exits 0" test $rc -eq 0
  refute "${s%% *} (node, no radio) sets no wireless option" grep -q "uci set wireless" "$LOG"
  refute "${s%% *} (node, no radio) does not restart wifi" grep -q "^wifi" "$LOG"
done
RADIO=1; run setapssidpw.sh NewSsid password123
check "setapssidpw.sh (node, radio) still sets the SSID" grep -qxF "uci set wireless.ap_2g_1.ssid=NewSsid" "$LOG"
check "setapssidpw.sh (node, radio) still restarts wifi" grep -q "^wifi" "$LOG"
RADIO=1; run setmeshssidpw.sh NewMesh password123
check "setmeshssidpw.sh (node, radio) still sets the mesh id" grep -qxF "uci set wireless.mesh0.mesh_id=NewMesh" "$LOG"
RADIO=1; run gobacktostatic.sh
check "gobacktostatic.sh (radio) still resets the SSID" grep -qF "uci set wireless.ap_2g_1.ssid=HaasMeshNewNode" "$LOG"
check "gobacktostatic.sh still sets the new-node address" grep -qF "uci set network.lan.ipaddr=192.168.2.19" "$LOG"

# hub branch: the command sent to every node (the hub itself included) starts with the guard
export FAKE_IP=192.168.2.1
RADIO=0; run setapssidpw.sh NewSsid password123
check "setapssidpw.sh (hub) guards the remote command" grep -q "^ssh 192.168.2.2 /root/script/hasradio.sh || exit 0; uci set wireless.ap_2g_1.ssid=" "$LOG"
check "setapssidpw.sh (hub) reaches the hub itself too" grep -q "^ssh 192.168.2.1 /root/script/hasradio.sh || exit 0; " "$LOG"
RADIO=0; run setmeshssidpw.sh NewMesh password123
check "setmeshssidpw.sh (hub) guards the remote command" grep -q "^ssh 192.168.2.2 /root/script/hasradio.sh || exit 0; uci set wireless.mesh0.mesh_id=" "$LOG"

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
finish
