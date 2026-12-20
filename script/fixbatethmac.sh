#!/bin/sh
# Give every wired batman-adv backhaul port (uci interface bat_eth*, e.g. lan3/lan4 on an RT3200,
# eth0 on a CF-EW72) a MAC that differs from the bridge's, which stops the
# "received packet on bat0 with own address as source address" warnings.
# The new MAC is 00: plus the last five octets of the first backhaul port's address.
# Idempotent. Usage: fixbatethmac.sh [--no-reload]   (--no-reload: caller commits/reloads)
first=""
for s in $(uci show network | sed -n 's/^network\.\(bat_eth[0-9]*\)=interface$/\1/p'); do
  dev=$(uci -q get network.$s.device)
  [ -n "$dev" ] && [ -r "/sys/class/net/$dev/address" ] || continue
  [ -n "$first" ] || first=$(cut -d: -f2- "/sys/class/net/$dev/address")
  uci set network.$s.macaddr="00:$first"
  echo "backhaul $s ($dev) -> 00:$first"
done
uci commit network
[ "$1" = "--no-reload" ] || /etc/init.d/network reload
