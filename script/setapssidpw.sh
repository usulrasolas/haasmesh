if [ $# -lt 2 ]; then echo "have to enter 2 arguments, an ssid and pw"; exit; fi
# an empty or placeholder name would be pushed to every node
case "$1" in ""|"no radio") echo "refusing the name '$1': enter the real name"; exit 1;; esac
if [ ${#1} -gt 32 ]; then echo "name too long - a Wi-Fi name has at most 32 characters"; exit 1; fi
if [ ${#2} -gt 63 ]; then echo "pw too long - has to be at most 63 characters"; exit; fi
if [ ${#2} -lt 8 ]; then echo "pw too short - has to be at least 8 characters"; exit; fi

D=$(dirname "$0")
. "$D/shq.sh"
S=$(shq "$1"); K=$(shq "$2")

if [ `sh "$D/myip.sh" | cut -f 4 -d . ` -eq 1 ]; then
echo "master hub"
# all nodes or none: see hubpush.sh. Usage on the hub: setapssidpw.sh <ssid> <password> [force]
sh "$D/hubpush.sh" "if [ -x /root/script/hasradio.sh ] && ! /root/script/hasradio.sh; then exit 0; fi; uci -q set wireless.ap_2g_1.ssid=$S; uci -q set wireless.ap_2g_1.key=$K; uci -q set wireless.ap_5g_1.ssid=$S; uci -q set wireless.ap_5g_1.key=$K; uci -q set wireless.ap_5g_2.ssid=$S; uci -q set wireless.ap_5g_2.key=$K" "$3" || exit 1

else
echo "just a node"
echo "Setting ssid to $S and a new pw for me"
sh "$D/hasradio.sh" || { echo "no radio on this node, nothing to set"; exit 0; }
uci -q set wireless.ap_2g_1.ssid="${1}"; uci -q set wireless.ap_2g_1.key="${2}"; uci -q set wireless.ap_5g_1.ssid="${1}"; uci -q set wireless.ap_5g_1.key="${2}"; uci -q set wireless.ap_5g_2.ssid="${1}"; uci -q set wireless.ap_5g_2.key="${2}"; uci commit; wifi

fi
