#!/bin/sh
# usage: hubpush.sh '<command that stages a change with uci set>' [force]      (run on the hub)
# Sends a Wi-Fi change to every node so that either all of them take it or none does.
#   1. Refuse if a node the hub knows is not reachable now: it would keep the old name or key,
#      and a node whose only link is the mesh could then only be fixed on site ("force" overrides,
#      and also skips a listed node that does not answer).
#   2. Stage the change on every reachable node (uci set, nothing applied). If one fails, undo all.
#   3. Only then tell every node to commit and restart Wi-Fi after the same 60 second delay, so every
#      node has its instruction before the first radio goes down.
D=$(dirname "$0")
W=${HAASMESH_WWW:-/www}
stage=$1; force=$2
SSH="ssh -o BatchMode=yes -o ConnectTimeout=8"
live=$(sh "$D/nodes.sh" | grep -vx "192.168.2.19")

missing=""
if [ -r "$W/allnodes.txt" ]; then
  for n in $(grep -xE '192\.168\.2\.([1-9]|1[0-8])' "$W/allnodes.txt"); do
    echo "$live" | grep -qx "$n" || missing="$missing $n"
  done
fi
if [ -n "$missing" ] && [ "$force" != force ]; then
  echo "NOT CHANGED. These nodes are in the hub's list but cannot be reached right now:$missing"
  echo "They would keep the old settings, and a node whose only link is the Wi-Fi mesh could then only be fixed on site."
  echo "Bring them back, or remove them from the list (removenode.sh <N>), or repeat the command on the hub with a third argument: force"
  exit 1
fi

staged=""; skipped=""
for n in $live; do
  echo "preparing node $n"
  $SSH "$n" "$stage"; rc=$?
  if [ $rc -eq 0 ]; then staged="$staged $n"
  elif [ $rc -eq 255 ] && [ "$force" = force ]; then
    # 255 = ssh itself could not connect. A listed address nobody answers at (a dead node, or a made-up
    # entry: any LAN device can add one) must not block a forced change.
    skipped="$skipped $n"
  else
    echo "NOT CHANGED: node $n did not accept the change. Undoing it on the nodes already prepared."
    for m in $staged $n; do $SSH "$m" "uci revert wireless"; done
    exit 1
  fi
done
[ -n "$staged" ] || { echo "NOT CHANGED: no node could be reached."; exit 1; }
bad=""
for n in $staged; do
  $SSH "$n" '[ -n "$(uci changes wireless)" ] || exit 0; uci commit wireless; ( sleep 60; wifi ) >/dev/null 2>&1 &' || bad="$bad $n"
done
[ -z "$skipped" ] || echo "SKIPPED (not reachable, still on the OLD settings):$skipped"
echo "Prepared on:$staged"
[ -z "$bad" ] || echo "WARNING: these nodes did not confirm the last step, check them:$bad"
echo "Wi-Fi restarts on every node in about a minute. Images built earlier still hold the old values: update your secrets file and rebuild before flashing another node."
