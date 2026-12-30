D=$(dirname "$0")
sh "$D/hasradio.sh" || { echo "no radio on this node, nothing to split"; exit 0; }
n=`sh "$D/myip.sh" | cut -f 4 -d . `
uci -q set wireless.ap_2g_1.ssid="HaasMeshWifi2g_w$n"
uci -q set wireless.ap_5g_1.ssid="HaasMeshWifi5g_w$n"
uci -q set wireless.ap_5g_2.ssid="HaasMeshWifi5g2_w$n"
uci changes
uci commit
wifi
