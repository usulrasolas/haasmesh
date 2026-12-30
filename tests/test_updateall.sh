# Firmware update of the whole mesh: every node downloads and checks first; only then do they all flash, the hub last
. "$(dirname "$0")/lib.sh"
S2="$TMP/script"; cp -r "$REPO/script" "$S2"
LOG="$TMP/ssh.log"; export LOG FAILN NONEW
# stub ssh: logs; "stage" answers STAGED (or fails for $FAILN, or "No new firmware" for $NONEW)
mkstub "$TMP/bin" ssh 'host=; while [ $# -gt 0 ]; do case "$1" in -o) shift 2;; *) host=$1; shift; break;; esac; done
echo "$host | $*" >> "$LOG"
case "$*" in *MODE=stage*) [ "$host" = "$FAILN" ] && { echo "updatefirmware: download failed"; exit 1; }
  [ "$host" = "$NONEW" ] && { echo "No new firmware (release 1, installed 1)"; exit 0; }; echo "STAGED 202612300600";; esac; exit 0'
printf 'echo 192.168.2.1\n' > "$S2/myip.sh"
printf 'printf "192.168.2.1\\n192.168.2.19\\n192.168.2.2\\n192.168.2.3\\n"\n' > "$S2/nodes.sh"
run() { : > "$LOG"; sh "$S2/updateall.sh" > "$TMP/out" 2>&1; }
check  "updateall.sh succeeds when every node stages" run
last_stage=$(grep -n "MODE=stage" "$LOG" | tail -1 | cut -d: -f1); first_flash=$(grep -n "MODE=flash" "$LOG" | head -1 | cut -d: -f1)
check  "every node has downloaded and checked its image before any node flashes" test "${last_stage:-99}" -lt "${first_flash:-0}"
check  "all three nodes stage" sh -c "test \$(grep -c 'MODE=stage' '$LOG') -eq 3"
check  "the hub is told to flash last" sh -c "grep 'MODE=flash' '$LOG' | tail -1 | grep -q '^192.168.2.1 '"
refute "the fresh-node address is not contacted" grep -q "^192.168.2.19 " "$LOG"
FAILN=192.168.2.3
refute "if one node cannot get its image, the update fails" run
refute "and NO node flashes" grep -q "MODE=flash" "$LOG"
check  "the failing node is named" grep -q "192.168.2.3" "$TMP/out"
FAILN=; NONEW=192.168.2.2
check  "a node that is already up to date does not block the others" run
refute "and is not told to flash" grep -q "^192.168.2.2 .*MODE=flash" "$LOG"
check  "the others flash" grep -q "^192.168.2.3 .*MODE=flash" "$LOG"
NONEW=
check  "the monitor tab's firmware button uses updateall.sh in the background" grep -q 'bg.sh /root/script/updateall.sh' "$REPO/monitor_tab.htm"

# ---- bg.sh: long actions survive the web page's 60 second limit
export HAASMESH_BG_DIR="$TMP/bg" HAASMESH_BG_WAIT=3
sh "$REPO/script/bg.sh" sh -c 'echo hello; echo "arg with space"' > "$TMP/out" 2>&1
check  "bg.sh shows the output of a short action" grep -qx hello "$TMP/out"
check  "bg.sh reports that it finished" grep -q "finished (exit 0)" "$TMP/out"
sh "$REPO/script/bg.sh" sh -c 'echo started; sleep 6; echo late' > "$TMP/out" 2>&1
check  "bg.sh returns while a long action is still running" grep -q "still running" "$TMP/out"
refute "a second action is refused while one runs" sh "$REPO/script/bg.sh" echo second
sleep 5; sh "$REPO/script/bg.sh" --show > "$TMP/out" 2>&1
check  "bg.sh --show prints the rest once it is done" sh -c "grep -qx late '$TMP/out' && grep -q 'finished (exit 0)' '$TMP/out'"
sh "$REPO/script/bg.sh" sh -c 'exit 3' > "$TMP/out" 2>&1
check  "a failed action shows its exit status" grep -q "finished (exit 3)" "$TMP/out"
for f in setapssidpw setmeshssidpw; do check "the tab runs $f.sh in the background" grep -q "bg.sh /root/script/$f.sh" "$REPO/monitor_tab.htm"; done
finish
