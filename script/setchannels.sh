#!/bin/sh
# Set this node's Wi-Fi channels.
#   setchannels.sh auto <N> [--no-reload]        N = the node's number (192.168.2.N), 1 to 17.
#                                                Run by lookforparent.sh when the node joins.
#   setchannels.sh <5 GHz|-> <2.4 GHz|-> [--no-reload]   by hand; "-" leaves that band alone.
#
# 2.4 GHz (every radio node): channel 1, 6 or 11, picked by N mod 3.
# 5 GHz clients (only on a node whose image names a radio in /etc/haasmesh/chanplan5: the wired
# house nodes): 36, 44 or 157, picked by N mod 3. Everywhere else the 5 GHz channel is fixed:
# the mesh is on 149, and the EA8300's lower radio is limited by hardware to 36-64.
# Use the manual form when two neighbouring nodes ended up on the same channel.
P=${HAASMESH_PRESET_DIR:-/etc/haasmesh}
die() { echo "setchannels: $*" >&2; exit 1; }
usage() { die "usage: setchannels.sh auto <N>  |  setchannels.sh <36|40|44|48|149|153|157|161|165|-> <1-11|-> [--no-reload]"; }

reload=1; args=""
for a in "$@"; do if [ "$a" = "--no-reload" ]; then reload=0; else args="$args $a"; fi; done
set -- $args
[ $# -eq 2 ] || usage

radio5=$(head -n 1 "$P/chanplan5" 2>/dev/null)
case "$radio5" in radio[0-9]) ;; *) radio5="" ;; esac

if [ "$1" = auto ]; then
  case "$2" in ""|*[!0-9]*) usage;; esac
  [ "$2" -ge 1 ] && [ "$2" -le 17 ] || die "node number must be 1 to 17"
  case $(( $2 % 3 )) in 0) c24=1; c5=36;; 1) c24=6; c5=44;; 2) c24=11; c5=157;; esac
  [ -n "$radio5" ] || c5="-"
else
  c5=$1; c24=$2
  case "$c5" in -|36|40|44|48|149|153|157|161|165) ;; *) die "5 GHz channel must be one of 36 40 44 48 149 153 157 161 165, or -";; esac
  case "$c24" in -|1|2|3|4|5|6|7|8|9|10|11) ;; *) die "2.4 GHz channel must be 1 to 11, or -";; esac
  [ "$c5" = "-" ] || [ -n "$radio5" ] || die "the 5 GHz channel of this node is fixed (mesh radio, or the EA8300's lower band); use - for it"
fi

changed=0
if [ "$c24" != "-" ] && uci -q get wireless.radio0 >/dev/null; then uci set wireless.radio0.channel=$c24; changed=1; fi
if [ "$c5" != "-" ]; then uci set wireless.$radio5.channel=$c5; changed=1; fi
[ $changed -eq 1 ] || { echo "setchannels: nothing to change"; exit 0; }
uci commit wireless
echo "channels: 2.4 GHz ${c24}, 5 GHz clients ${c5}"
[ $reload -eq 0 ] || wifi reload
