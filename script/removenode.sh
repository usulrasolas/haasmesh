# Remove node N (192.168.2.N) from the hub's node list and forget its ssh host key.
# Run it after re-flashing or replacing a unit: its old number becomes free again, and the hub accepts
# the unit's new host key at that address (the hub refuses a changed key otherwise).
W=${HAASMESH_WWW:-/www}
echo "<pre>"
case "$1" in ""|*[!0-9]*|0*) echo "usage: removenode.sh <node number, 1 to 19>"; echo "</pre>"; exit 1;; esac
[ "$1" -le 19 ] || { echo "usage: removenode.sh <node number, 1 to 19>"; echo "</pre>"; exit 1; }
echo "Will remove node $1 "
grep -vxF "192.168.2.$1" $W/allnodes.txt > /tmp/allnodes.rm.$$; cp /tmp/allnodes.rm.$$ $W/allnodes.txt; rm -f /tmp/allnodes.rm.$$
ssh-keygen -R "192.168.2.$1" >/dev/null 2>&1
cat $W/allnodes.txt
echo "</pre>"
