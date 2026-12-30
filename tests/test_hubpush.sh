# Changing the Wi-Fi or mesh name/key from the hub must reach every node or none, and joining must be safe
. "$(dirname "$0")/lib.sh"
S2="$TMP/script"; cp -r "$REPO/script" "$S2"
WWW="$TMP/www"; mkdir -p "$WWW"; export HAASMESH_WWW="$WWW"
LOG="$TMP/ssh.log"; export LOG FAIL_HOST SSID19
# stub ssh: logs "<host> | <command>", fails for $FAIL_HOST, and answers the "what is the name" questions
mkstub "$TMP/bin" ssh 'host=; opts=; while [ $# -gt 0 ]; do case "$1" in -o) opts="$opts $2"; shift 2;; *) host=$1; shift; break;; esac; done
echo "$host |$opts | $*" >> "$LOG"
[ "$host" = "$FAIL_HOST" ] && exit 255
case "$*" in *"uci get wireless.ap_2g_1.ssid"*) if [ "$host" = 192.168.2.19 ]; then echo HaasMeshNewNode; else echo FarmWifi; fi;; *"uci get wireless.mesh0.mesh_id"*) echo FarmMesh;; esac; exit 0'
mkstub "$TMP/bin" uci 'case "$*" in *"show wireless"*) exit 0;; "-q get wireless.mesh0") exit 1;; esac; exit 0'   # the hub: no radio
printf 'echo 192.168.2.1\n' > "$S2/myip.sh"
printf 'printf "192.168.2.1\\n192.168.2.19\\n192.168.2.2\\n192.168.2.3\\n"\n' > "$S2/nodes.sh"
run() { : > "$LOG"; sh "$S2/$@" > "$TMP/out" 2>&1; }
N32=abcdefghijklmnopqrstuvwxyz012345; N33=${N32}6

for s in setapssidpw.sh setmeshssidpw.sh; do
  refute "$s refuses a 33-character name (the radio would not start)" run $s "$N33" password123
  refute "$s with a too-long name contacts no node" test -s "$LOG"
  check  "$s accepts a 32-character name" run $s "$N32" password123
done

rm -f "$WWW/allnodes.txt"
check  "setapssidpw.sh on the hub succeeds when every node answers" run setapssidpw.sh NewName password123
refute "the fresh-node address 192.168.2.19 is never contacted" grep -q "^192.168.2.19 " "$LOG"
check  "connections cannot hang: batch mode and a connect time-out" sh -c "! grep -v 'BatchMode=yes ConnectTimeout=' '$LOG' | grep -q ."
last_stage=$(grep -n "for s in ap_2g_1 ap_5g_1 ap_5g_2" "$LOG" | tail -1 | cut -d: -f1); first_apply=$(grep -n "uci commit wireless" "$LOG" | head -1 | cut -d: -f1)
check  "the change is staged on EVERY node before any node applies it" test "${last_stage:-99}" -lt "${first_apply:-0}"
refute "staging does not commit or restart Wi-Fi" sh -c "grep 'for s in ap_2g_1' '$LOG' | grep -qE 'commit|wifi'"
check  "every node applies after a common delay long enough to reach them all" sh -c "test \$(grep -c 'sleep 60; wifi' '$LOG') -eq 3"
check  "the remote command skips a node without a radio" grep -q "| if \[ -x /root/script/hasradio.sh \] && ! /root/script/hasradio.sh; then exit 0; fi; for s in ap_2g_1 ap_5g_1 ap_5g_2; do uci -q get wireless" "$LOG"

FAIL_HOST=192.168.2.3
refute "if one node does not take the change, the command fails" run setapssidpw.sh NewName password123
refute "then NO node commits or restarts Wi-Fi" grep -qE "uci commit|wifi \)" "$LOG"
check  "the nodes already staged are told to drop the change" grep -q "^192.168.2.2 .*uci revert wireless" "$LOG"
check  "the message names the node that failed" grep -q "192.168.2.3" "$TMP/out"
FAIL_HOST=

printf '192.168.2.2\n192.168.2.3\n192.168.2.7\n' > "$WWW/allnodes.txt"
refute "a node that is in the hub's list but not reachable stops the change" run setmeshssidpw.sh NewMesh password123
check  "the message names the unreachable node" grep -q "192.168.2.7" "$TMP/out"
refute "nothing was sent to any node" test -s "$LOG"
check  "a third argument 'force' goes ahead anyway" run setmeshssidpw.sh NewMesh password123 force
check  "the mesh change skips nodes without a mesh radio" grep -q "| if \[ -x /root/script/hasmesh.sh \] && ! /root/script/hasmesh.sh; then exit 0; fi; uci -q get wireless.mesh0 >/dev/null || exit 0; uci set wireless.mesh0.mesh_id=" "$LOG"
rm -f "$WWW/allnodes.txt"

# the name shown in the monitor tab must come from a joined node, never from a fresh one at .19
run getapssid.sh
check  "getapssid.sh on the hub reports a joined node's Wi-Fi name" grep -qx FarmWifi "$TMP/out"
refute "getapssid.sh never asks the fresh-node address" grep -q "^192.168.2.19 " "$LOG"
run getmeshname.sh
refute "getmeshname.sh never asks the fresh-node address" grep -q "^192.168.2.19 " "$LOG"

# ---- picking a node number
P="$REPO/script/picknode.sh"; L="$TMP/list"
printf '192.168.2.1\n192.168.2.2\n192.168.2.3\n' > "$L"; check "picknode.sh takes the lowest free number" sh -c "test \"\$(sh '$P' '$L')\" = 4"
: > "$L"; check "picknode.sh starts at 2" sh -c "test \"\$(sh '$P' '$L')\" = 2"
printf '192.168.2.2\n192.168.2.4\n' > "$L"; check "picknode.sh reuses a freed number" sh -c "test \"\$(sh '$P' '$L')\" = 3"
for i in 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17; do echo "192.168.2.$i"; done > "$L"
refute "picknode.sh fails when 2 to 17 are all taken" sh "$P" "$L"
check  "and prints no number then (a node must not take a client address)" sh -c "test -z \"\$(sh '$P' '$L' 2>/dev/null)\""
refute "picknode.sh fails when there is no list" sh "$P" "$TMP/no-such-file"
J="$REPO/script/lookforparent.sh"
check  "lookforparent.sh picks its number with picknode.sh" grep -q "picknode.sh" "$J"
refute "a joining node can no longer make itself a second hub" grep -qE "going static as hub|ipaddr='192\.168\.2\.1'" "$J"
check  "lookforparent.sh downloads the node list to a fresh file each time" grep -q 'wget -q -O "$T.nodes"' "$J"
refute "lookforparent.sh writes its scratch files to RAM, not to flash" grep -qE "> dhcp\.log|> Nips\.txt" "$J"
check  "lookforparent.sh waits between attempts" grep -q "sleep 30" "$J"

# ---- the staged commands must succeed on real units: most have no ap_5g_2 section, wired ones no mesh0
# here ssh RUNS the command, against a uci that knows only the sections in $SECTIONS (like the real one, "set" on a missing section fails)
mkstub "$TMP/bin" uci 'echo "uci $*" >> "$ULOG"; q=0; [ "$1" = -q ] && { q=1; shift; }
case "$1" in get|set) sec=$(echo "$2" | cut -d. -f2 | cut -d= -f1); case " $SECTIONS " in *" $sec "*) exit 0;; *) exit 1;; esac;; changes) echo x;; esac; exit 0'
mkstub "$TMP/bin" ssh 'host=; while [ $# -gt 0 ]; do case "$1" in -o) shift 2;; *) host=$1; shift; break;; esac; done
echo "$host | $*" >> "$LOG"; [ "$host" = "$FAIL_HOST" ] && exit 255; [ "$host" = "$BAD_HOST" ] && exit 1; sh -c "$*"'
ULOG="$TMP/uci.log"; export ULOG SECTIONS BAD_HOST
printf 'printf "192.168.2.1\\n192.168.2.2\\n192.168.2.3\\n"\n' > "$S2/nodes.sh"
SECTIONS="radio0 ap_2g_1 ap_5g_1"; : > "$ULOG"
check  "an AP change succeeds on units without a second 5 GHz radio" run setapssidpw.sh NewName password123
check  "it sets the sections the unit has" grep -q "set wireless.ap_5g_1.key=password123" "$ULOG"
refute "it does not try to set a section the unit lacks" grep -q "set wireless.ap_5g_2" "$ULOG"
SECTIONS="radio0 ap_2g_1"; check "a mesh change succeeds on units without a mesh radio" run setmeshssidpw.sh NewMesh password123
SECTIONS="radio0 ap_2g_1 ap_5g_1"
BAD_HOST=192.168.2.3; : > "$LOG"
refute "a node that rejects the change stops it" run setapssidpw.sh NewName password123
check  "the node that failed is told to drop its half-made change too" grep -q "^192.168.2.3 | uci revert wireless" "$LOG"
refute "force does not push past a node that is reachable but rejects the change" run setapssidpw.sh NewName password123 force
BAD_HOST=; FAIL_HOST=192.168.2.3
refute "an unreachable node stops the change" run setapssidpw.sh NewName password123
check  "with force, an unreachable node is skipped and the others change" run setapssidpw.sh NewName password123 force
check  "and the skipped node is named" grep -q "SKIPPED.*192.168.2.3" "$TMP/out"
FAIL_HOST=
printf 'true\n' > "$S2/nodes.sh"
refute "with no node found, nothing is reported as changed" run setapssidpw.sh NewName password123 force
check  "and it says so" grep -q "NOT CHANGED" "$TMP/out"
# nodes.sh on a node that is not on the mesh prints its gateway: still only a node address
mkstub "$TMP/bin" batctl 'echo "Error - mesh not there"; exit 1'; mkstub "$TMP/bin" route 'echo "default         10.9.9.1        0.0.0.0         UG    0      0        0 eth0"'
check  "nodes.sh never prints an address outside the node range, mesh or no mesh" sh -c "test -z \"\$(sh '$REPO/script/nodes.sh')\""
finish
