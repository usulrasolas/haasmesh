# Prints the hidden mesh name. See getapssid.sh for why a node without a radio asks the others.
D=$(dirname "$0")
if sh "$D/hasradio.sh"; then uci get wireless.mesh0.mesh_id; exit; fi
me=$(sh "$D/myip.sh")
for n in $(sh "$D/nodes.sh"); do
  [ "$n" = "$me" ] && continue
  s=$(ssh -o BatchMode=yes -o ConnectTimeout=3 "$n" "uci get wireless.mesh0.mesh_id" 2>/dev/null)
  [ -n "$s" ] && { printf '%s\n' "$s"; exit 0; }
done
echo HaasMesh
