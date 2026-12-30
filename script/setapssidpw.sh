if [ $# -lt 2 ]; then echo "have to enter 2 arguments, an ssid and pw"; exit; fi
# an empty or placeholder name would be pushed to every node
case "$1" in ""|"no radio") echo "refusing the name '$1': enter the real name"; exit 1;; esac
if [ ${#2} -gt 63 ]; then echo "pw too long - has to be at most 63 characters"; exit; fi
if [ ${#2} -lt 8 ]; then echo "pw too short - has to be at least 8 characters"; exit; fi

D=$(dirname "$0")
. "$D/shq.sh"
S=$(shq "$1"); K=$(shq "$2")

if [ `sh "$D/myip.sh" | cut -f 4 -d . ` -eq 1 ]; then
echo "master hub"

for n in `sh "$D/nodes.sh"`; do
   if [ $n == "192.168.2.19" ]; then echo "skipping 192.168.2.19"; continue; fi # don't try to do this dummy node
   echo "Setting ssid to $S and a new pw for node $n "
   ssh $n "if [ -x /root/script/hasradio.sh ] && ! /root/script/hasradio.sh; then exit 0; fi; uci -q set wireless.ap_2g_1.ssid=$S; uci -q set wireless.ap_2g_1.key=$K; uci -q set wireless.ap_5g_1.ssid=$S; uci -q set wireless.ap_5g_1.key=$K; uci -q set wireless.ap_5g_2.ssid=$S; uci -q set wireless.ap_5g_2.key=$K; uci commit; /root/script/wifi10s.sh &"
done

else
echo "just a node"
echo "Setting ssid to $S and a new pw for me"
sh "$D/hasradio.sh" || { echo "no radio on this node, nothing to set"; exit 0; }
uci -q set wireless.ap_2g_1.ssid="${1}"; uci -q set wireless.ap_2g_1.key="${2}"; uci -q set wireless.ap_5g_1.ssid="${1}"; uci -q set wireless.ap_5g_1.key="${2}"; uci -q set wireless.ap_5g_2.ssid="${1}"; uci -q set wireless.ap_5g_2.key="${2}"; uci commit; wifi

fi
