sh "$(dirname "$0")/hasradio.sh" || { echo "no radio"; exit 0; }
uci get wireless.ap_2g_1.ssid
