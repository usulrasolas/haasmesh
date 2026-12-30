#!/bin/sh
# Update the firmware of the whole mesh (run on the hub; on another node it updates just that node).
#   1. Every node downloads its image, checks the signature and checksum and dry-runs it. Nothing is flashed.
#   2. If any node failed, stop: no node is flashed, so the mesh never ends up on mixed versions because
#      a relay rebooted while the nodes behind it were still downloading.
#   3. Only then every node flashes what it has staged; the hub is told last.
D=$(dirname "$0")
SSH="ssh -o BatchMode=yes -o ConnectTimeout=8"
if [ "$(sh "$D/myip.sh" | cut -f 4 -d .)" != 1 ]; then echo "just a node: updating myself"; exec sh "$D/updatefirmware.sh"; fi
T=/tmp/updateall.$$; mkdir -p "$T"
nodes=$(sh "$D/nodes.sh" | grep -vx "192.168.2.19")
[ -n "$nodes" ] || { echo "NOT UPDATED: no node found"; exit 1; }
echo "Step 1: every node downloads and checks its image (nothing is flashed yet)"
for n in $nodes; do
  ( $SSH "$n" "HAASMESH_FW_MODE=stage /root/script/updatefirmware.sh" > "$T/$n.out" 2>&1; echo $? > "$T/$n.rc" ) &
done
wait
failed=""; staged=""
for n in $nodes; do
  rc=$(cat "$T/$n.rc" 2>/dev/null)
  if [ "$rc" != 0 ]; then failed="$failed $n"; echo "$n: FAILED: $(tail -1 "$T/$n.out")"
  elif grep -q "^STAGED " "$T/$n.out"; then staged="$staged $n"; echo "$n: ready ($(grep "^STAGED " "$T/$n.out"))"
  else echo "$n: $(tail -1 "$T/$n.out")"; fi
done
rm -rf "$T"
if [ -n "$failed" ]; then echo "NOT UPDATED: these nodes could not get or check their image:$failed. No node was flashed."; exit 1; fi
[ -n "$staged" ] || { echo "Nothing to do: every node is up to date."; exit 0; }
echo "Step 2: flashing"
hub=""
for n in $staged; do
  if [ "$n" = "192.168.2.1" ]; then hub=1; continue; fi
  $SSH "$n" "HAASMESH_FW_MODE=flash /root/script/updatefirmware.sh" 2>&1 | tail -1
done
[ -z "$hub" ] || $SSH 192.168.2.1 "HAASMESH_FW_MODE=flash /root/script/updatefirmware.sh" 2>&1 | tail -1
echo "Each node flashes in about 30 seconds and reboots; the mesh is back in a few minutes. Settings are kept."
