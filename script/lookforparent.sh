# Run on a freshly flashed node (192.168.2.19): find the hub, take a node number, configure, join.
# The hub is always the wired gateway (NanoPi R4S, 192.168.2.1). A node never makes itself the hub.
PARENT=0
T=/tmp/lookforparent.$$      # scratch files in RAM, not on flash
while [ $PARENT == 0 ]; do
echo "looking for parent..."
i2cset -y 2 0x48 5 5 5 0 i #for luma, spinning purple

#see if I can get an IP from the DHCP server (the hub), over my cable or over the mesh
udhcpc -i br-lan -s " " -n -q -R -f -S -t 20 -A 10 > "$T.dhcp" 2>&1 # wait up to 10s for a lease
if grep obtained "$T.dhcp" | grep -q "192\.168\.2\."; then
  echo "the hub answered"
  rm -f "$T.nodes"
  if wget -q -O "$T.nodes" http://192.168.2.1/allnodes.txt && n=$(sh /root/script/picknode.sh "$T.nodes"); then
    myip="192.168.2.$n"
    PARENT=2 # the hub is there and I have a free node number
    echo "based on the hub's node list, using ip \"${myip}\""
    wget -q -O - "http://192.168.2.1/cgi-bin/newhaasnode?newhaasnodeip=${myip}&extra=0" # tell the hub about me
  else
    echo "no node list from the hub yet, or node numbers 2 to 17 are all taken (free one on the hub with removenode.sh <N>); staying at 192.168.2.19"
  fi
fi
rm -f "$T.dhcp" "$T.nodes"
echo "PARENT = $PARENT"
[ $PARENT -ne 0 ] || sleep 30

if [ $PARENT -eq 2 ]; then
echo "going static as satellite"
uci set network.lan.proto='static'
uci set network.lan.ipaddr=$myip
uci set network.lan.netmask='255.255.255.0'
uci set network.lan.gateway='192.168.2.1'
uci set network.lan.dns='192.168.2.1'

uci set dhcp.lan.ignore='1'
uci del dhcp.lan.start
uci del dhcp.lan.limit
uci del dhcp.lan.leasetime
uci del dhcp.lan.force
uci del dhcp.lan.ra
uci del dhcp.lan.dhcpv6
uci del dhcp.lan.ra_management

apssid=$(sh /root/script/apssid.sh)   # the name the image was built with, or HaasMeshWifi
uci -q set wireless.ap_2g_1.ssid="$apssid"
uci -q set wireless.ap_5g_1.ssid="$apssid"
uci -q set wireless.ap_5g_2.ssid="$apssid"

fi

#if [ $PARENT -eq 0 ]; then exit; fi
done # looping until we find a parent

echo "setting Wi-Fi channels for node $myip"
sh /root/script/setchannels.sh auto "$(echo $myip | cut -f 4 -d .)" --no-reload

echo "fixing backhaul mac address(es)"
/root/script/fixbatethmac.sh --no-reload

echo "setting hostname"
myipshort=`echo $myip | cut -f 4 -d . `
uci set system.@system[0].hostname="MaxwellMesh_$myipshort"

uci set luci.sauth.sessiontime='360000' # to change session root auth timeout

echo "committing changes and restarting iface"
uci changes
uci commit
i2cset -y 2 0x48 3 4 2 0 i #for luma, dim solid blue
/etc/init.d/network reload
wifi reload
/etc/init.d/odhcpd restart
/etc/init.d/dnsmasq restart
echo "done finding parent"
i2cset -y 2 0x48 3 5 2 0 i #for luma, dim solid purple

#ip has changed, so may need to be master now
killall alfred
/root/script/myip.sh

ash /etc/rc.local # restart some stuff
