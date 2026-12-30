#!/bin/sh
# usage: picknode.sh <copy of the hub's node list>
# Prints the lowest node number from 2 to 17 that is not in the list, and exits 0.
# Exits 1 and prints nothing when there is no list or every number is taken: the caller must then
# stay at 192.168.2.19, never take an address from the hub's client pool (.20 and up).
[ -f "$1" ] || { echo "picknode: no node list" >&2; exit 1; }
for i in 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17; do
  grep -qx "192\.168\.2\.$i" "$1" || { echo "$i"; exit 0; }
done
echo "picknode: node numbers 2 to 17 are all taken" >&2
exit 1
