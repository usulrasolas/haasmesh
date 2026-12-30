# Prints the hidden mesh name. A node without a mesh radio (the R4S, the wired house nodes) asks the
# others; see getapssid.sh for why this must be the real name.
D=$(dirname "$0")
if sh "$D/hasmesh.sh"; then uci get wireless.mesh0.mesh_id; exit; fi
me=$(sh "$D/myip.sh")
for n in $(sh "$D/nodes.sh"); do
  [ "$n" = "$me" ] && continue
  [ "$n" = "192.168.2.19" ] && continue   # a fresh node still carries the placeholder name
  s=$(ssh -o BatchMode=yes -o ConnectTimeout=3 "$n" "uci get wireless.mesh0.mesh_id" 2>/dev/null)
  [ -n "$s" ] && { printf '%s\n' "$s"; exit 0; }
done
echo HaasMesh
