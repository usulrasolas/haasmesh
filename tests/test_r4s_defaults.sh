# First-boot script of the R4S (device/r4s/etc/uci-defaults/90-haasmesh-r4s), run against stub uci/jsonfilter
. "$(dirname "$0")/lib.sh"
SCRIPT="$REPO/device/r4s/etc/uci-defaults/90-haasmesh-r4s"
LOG="$TMP/uci.log"; STATE="$TMP/uci.state"; export LOG STATE
# stub uci: logs every call; "-q get X" answers from $STATE (lines "X=value")
mkstub "$TMP/bin" uci 'echo "$*" >> "$LOG"
if [ "$1" = "-q" ] && [ "$2" = "get" ]; then v=$(grep "^$3=" "$STATE" 2>/dev/null | head -1) || exit 1; [ -n "$v" ] || exit 1; echo "${v#*=}"; fi
exit 0'
mkstub "$TMP/bin" jsonfilter 'case "$*" in *network.wan.macaddr*) echo "$STUB_WAN";; *network.lan.macaddr*) echo "$STUB_LAN";; esac'
runit() { : > "$LOG"; STUB_WAN=$1 STUB_LAN=$2 sh "$SCRIPT" >/dev/null 2>&1; }
did() { check "$1" grep -qxF -- "$2" "$LOG"; }

check "the script exists" test -f "$SCRIPT"
: > "$STATE"
check "first run exits 0" runit 9a:11:22:33:44:55 9a:11:22:33:44:56
did "WAN MAC pinned on eth0"            "set network.wan_dev.macaddr=9a:11:22:33:44:55"
did "LAN MAC pinned on eth1"            "set network.eth1_dev.macaddr=9a:11:22:33:44:56"
did "LAN MAC pinned on eth1.10"         "set network.eth1_lan.macaddr=9a:11:22:33:44:56"
did "LAN MAC pinned on the bridge (the gateway address clients see)" "set network.br_lan.macaddr=9a:11:22:33:44:56"
did "backhaul MAC is 00: + last five"   "set network.eth1_bh.macaddr=00:11:22:33:44:56"
did "DHCP range starts at .20"          "set dhcp.lan.start=20"
did "DHCP range holds 230 addresses"    "set dhcp.lan.limit=230"
did "DHCP lease time is 12h"            "set dhcp.lan.leasetime=12h"
did "hostname is MaxwellMesh_1"         "set system.@system[0].hostname=MaxwellMesh_1"
did "LuCI session time as on other hubs" "set luci.sauth.sessiontime=360000"
did "service zone created"              "set firewall.haas_service=zone"
did "service zone is named"             "set firewall.haas_service.name=service"
did "service zone covers the interface" "add_list firewall.haas_service.network=service"
did "service zone accepts input"        "set firewall.haas_service.input=ACCEPT"
did "service zone forwards nothing"     "set firewall.haas_service.forward=REJECT"
did "internet side: unasked-for traffic is dropped silently" "set firewall.@zone[1].input=DROP"
did "internet side: what is dropped is logged"   "set firewall.@zone[1].log=1"
did "internet side: logging is rate-limited"     "set firewall.@zone[1].log_limit=10/minute"
did "the log buffer is big enough to look back"  "set system.@system[0].log_size=1024"
check "changes are committed" grep -q "^commit" "$LOG"

# Review Focus 1: a re-run after an update that kept the config changes nothing
cat > "$STATE" <<'S'
network.wan_dev.macaddr=9a:11:22:33:44:55
network.eth1_dev.macaddr=9a:11:22:33:44:56
network.eth1_lan.macaddr=9a:11:22:33:44:56
network.eth1_bh.macaddr=00:11:22:33:44:56
network.br_lan.macaddr=9a:11:22:33:44:56
firewall.haas_service=zone
S
check  "second run exits 0" runit 9a:aa:aa:aa:aa:01 9a:aa:aa:aa:aa:02
refute "second run sets nothing (MACs and zone stay)" grep -qE "^(set|add_list|delete|add) " "$LOG"

# Review Focus 2: no usable MAC in board.json
: > "$STATE"
check  "run without MACs exits 0" runit "" ""
refute "no macaddr is written without a MAC" grep -q "macaddr" "$LOG"
check  "the rest of the setup still happens" grep -qxF "set dhcp.lan.start=20" "$LOG"
check  "run with a malformed MAC exits 0" runit "zz:zz" "1234"
refute "a malformed MAC is not written" grep -q "macaddr=" "$LOG"
finish
