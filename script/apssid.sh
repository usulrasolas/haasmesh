#!/bin/sh
# Prints the Wi-Fi name a node uses once it has joined the mesh: the name the image was built
# with (AP_SSID in the secrets file), or the stock "HaasMeshWifi". setapssidpw.sh changes it later.
P=${HAASMESH_PRESET_DIR:-/etc/haasmesh}
ssid=$(head -n 1 "$P/ap_ssid" 2>/dev/null)
[ -n "$ssid" ] || ssid=HaasMeshWifi
printf '%s\n' "$ssid"
