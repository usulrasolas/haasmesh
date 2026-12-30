# Prints the Wi-Fi name of the mesh. The monitor tab shows it in a field and sends that field back
# when only the password is changed, so this must always be the real name.
D=$(dirname "$0")
if sh "$D/hasradio.sh"; then uci get wireless.ap_2g_1.ssid; exit; fi
# no radio here (the R4S hub): ask the radio nodes, then fall back to the name the image was built with
me=$(sh "$D/myip.sh")
for n in $(sh "$D/nodes.sh"); do
  [ "$n" = "$me" ] && continue
  [ "$n" = "192.168.2.19" ] && continue   # a fresh node still carries the placeholder name
  s=$(ssh -o BatchMode=yes -o ConnectTimeout=3 "$n" "uci get wireless.ap_2g_1.ssid" 2>/dev/null)
  [ -n "$s" ] && { printf '%s\n' "$s"; exit 0; }
done
sh "$D/apssid.sh"
