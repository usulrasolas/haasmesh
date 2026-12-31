#!/bin/sh
# PROTOTYPE (not used by any button yet). What this radio hears, one line per network: <address> <MHz> <dBm>
#   chanscan.sh <interface>     scan with that AP interface (Wi-Fi on that radio pauses for a few seconds)
#   chanscan.sh parse           read "iw dev <if> scan" output from stdin (for tests)
# Only the address, frequency and signal are taken, and only from lines iw itself starts in the fixed
# places. Network names come from strangers and are never read, so a name cannot forge an entry.
parse() {
  awk '
    function flush() { if (mac != "" && freq != "" && sig != "") print mac, freq, sig; mac = freq = sig = "" }
    /^BSS [0-9a-f][0-9a-f](:[0-9a-f][0-9a-f])+\(on / { flush(); m = substr($2, 1, 17); if (m ~ /^([0-9a-f][0-9a-f]:)+[0-9a-f][0-9a-f]$/ && length(m) == 17) mac = m; next }
    /^\tfreq: [0-9]+(\.[0-9]+)?$/ { if (mac != "" && freq == "") freq = int($2); next }
    /^\tsignal: -?[0-9]+\.[0-9]+ dBm$/ { if (mac != "" && sig == "") { s = $2 + 0; sig = int(s); if (sig > s) sig-- } next }
    END { flush() }'
}
case "$1" in
  parse) parse ;;
  ""|*[!A-Za-z0-9._-]*) echo "usage: chanscan.sh <interface> | parse" >&2; exit 1 ;;
  *) ${HAASMESH_IW:-iw} dev "$1" scan ap-force 2>/dev/null | parse ;;
esac
