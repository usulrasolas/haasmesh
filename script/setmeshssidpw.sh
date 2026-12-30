
if [ $# -lt 2 ]; then echo "have to enter 2 arguments, an ssid and pw"; exit; fi
# an empty or placeholder name would be pushed to every node
case "$1" in ""|"no radio") echo "refusing the name '$1': enter the real name"; exit 1;; esac
if [ ${#1} -gt 32 ]; then echo "name too long - a mesh name has at most 32 characters"; exit 1; fi
if [ ${#2} -gt 63 ]; then echo "pw too long - has to be at most 63 characters"; exit; fi
if [ ${#2} -lt 8 ]; then echo "pw too short - has to be at least 8 characters"; exit; fi

D=$(dirname "$0")
. "$D/shq.sh"
S=$(shq "$1"); K=$(shq "$2")

if [ `sh "$D/myip.sh" | cut -f 4 -d . ` -eq 1 ]; then
echo "master hub"
# all nodes or none: see hubpush.sh. Usage on the hub: setmeshssidpw.sh <mesh name> <password> [force]
sh "$D/hubpush.sh" "if [ -x /root/script/hasmesh.sh ] && ! /root/script/hasmesh.sh; then exit 0; fi; uci -q get wireless.mesh0 >/dev/null || exit 0; uci set wireless.mesh0.mesh_id=$S && uci set wireless.mesh0.key=$K || exit 1" "$3" || exit 1

else
echo "just a node"

   echo "Setting mesh ssid to $S and a new pw for me"
   sh "$D/hasmesh.sh" || { echo "no mesh radio on this node, nothing to set"; exit 0; }
   uci set wireless.mesh0.mesh_id="${1}"
   uci set wireless.mesh0.key="${2}"
   uci changes
   uci commit
   wifi

fi
