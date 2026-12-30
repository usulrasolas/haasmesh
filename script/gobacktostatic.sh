# Turns THIS node back into a fresh node at 192.168.2.19 (it then looks for the hub again).
# Never on the hub: it is the gateway and must stay at 192.168.2.1.
if [ "$(sh "$(dirname "$0")/myip.sh")" = "192.168.2.1" ]; then echo "this is the hub (192.168.2.1): not changing its address"; exit 1; fi
echo "going static 19"
uci set network.lan.proto='static'
uci set network.lan.ipaddr='192.168.2.19'
uci set network.lan.netmask='255.255.255.0'
uci set network.lan.gateway='192.168.2.1'
uci set network.lan.dns='192.168.2.1'
if sh "$(dirname "$0")/hasradio.sh"; then
uci -q set wireless.ap_2g_1.ssid='HaasMeshNewNode'
uci -q set wireless.ap_5g_1.ssid='HaasMeshNewNode'
uci -q set wireless.ap_5g_2.ssid='HaasMeshNewNode'
fi
uci changes
uci commit
/etc/init.d/network reload
#wifi reload

