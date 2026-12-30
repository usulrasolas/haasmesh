# Shipped uci files parse, and network_r4s holds the values the design fixes
. "$(dirname "$0")/lib.sh"
C="$REPO/etc/config"
# dump <file>: one "section.option=value" line per option/list (anonymous sections are named by type)
dump() {
  awk '
    /^[ \t]*(#|$)/ { next }
    $1=="config" { sec=($3!="")?$3:$2; gsub(/\047/,"",sec); next }
    $1=="option" || $1=="list" { v=$0; sub(/^[ \t]*(option|list)[ \t]+[^ \t]+[ \t]+/,"",v); gsub(/^\047|\047$/,"",v); print sec "." $2 "=" v; next }
    { print "BAD LINE " NR ": " $0; bad=1 }
    END { exit bad }' "$1"
}
for d in rt3200 luma ea8300 ew72; do
  check "network_$d parses" dump "$C/network_$d"
  check "wireless_$d parses" dump "$C/wireless_$d"
done
check "network_r4s parses" dump "$C/network_r4s"
dump "$C/network_r4s" > "$TMP/r4s" 2>/dev/null
has() { check "network_r4s: $1" grep -qxF "$1" "$TMP/r4s"; }
hasnot() { refute "network_r4s has no $1" grep -q "^$1" "$TMP/r4s"; }
has "wan_dev.name=eth0"
has "eth1_dev.name=eth1";      has "eth1_dev.mtu=1560"
has "eth1_lan.type=8021q";     has "eth1_lan.ifname=eth1"; has "eth1_lan.vid=10"; has "eth1_lan.name=eth1.10"; has "eth1_lan.mtu=1500"
has "eth1_bh.type=8021q";      has "eth1_bh.ifname=eth1";  has "eth1_bh.vid=20";  has "eth1_bh.name=eth1.20";  has "eth1_bh.mtu=1560"
has "br_lan.name=br-lan";      has "br_lan.type=bridge";   has "br_lan.ports=eth1.10"; has "br_lan.ports=bat0"
has "lan.device=br-lan";       has "lan.proto=static";     has "lan.ipaddr=192.168.2.1"; has "lan.netmask=255.255.255.0"
has "bat_eth1.proto=batadv_hardif"; has "bat_eth1.master=bat0"; has "bat_eth1.device=eth1.20"
has "service.device=eth1";     has "service.proto=static"; has "service.ipaddr=192.168.3.1"; has "service.netmask=255.255.255.0"
has "wan.device=eth0";         has "wan.proto=dhcp";       has "wan6.device=eth0"; has "wan6.proto=dhcpv6"
hasnot "bat_mesh0\\."          # no radio
hasnot "lan\\.gateway="        # the hub is the gateway
hasnot "bat_eth1\\.mtu="       # netifd ignores interface-level MTU/MAC when the device has its own section
hasnot "bat_eth1\\.macaddr="
dump "$C/network_rt3200" | grep '^bat0\.' | sort > "$TMP/a"; grep '^bat0\.' "$TMP/r4s" | sort > "$TMP/b"
check "bat0 options match the RT3200's" sh -c "test -s '$TMP/a' && cmp -s '$TMP/a' '$TMP/b'"
finish
