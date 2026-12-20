#!/bin/sh
# Prepare an OpenWrt build tree for one haasmesh device.
#
#   cd openwrt
#   haasmesh/script/setupnodebuild.sh <rt3200|luma|ea8300|ew72>
#   make -j$(nproc)
#
# Secrets (never in git) come from a file OUTSIDE this repo, default ~/.haasmesh-secrets,
# or the path in $HAASMESH_SECRETS. It is a shell fragment with two lines:
#   MESH_KEY='mesh SAE passphrase, 8-63 chars'
#   AP_KEY='initial access-point WPA2 passphrase, 8-63 chars'
# Quote characters (') are not allowed in either value.
set -e
H=haasmesh
COMMON_DEVICES="rt3200 luma ea8300 ew72"
die() { echo "setupnodebuild: $*" >&2; exit 1; }

dev=$1
[ -n "$dev" ] || die "usage: $0 <device>   (run from the openwrt directory)"
[ -d "$H/etc/config" ] || die "run from the openwrt directory that contains $H/"
[ -f "$H/etc/config/network_$dev" ] && [ -f "$H/etc/config/wireless_$dev" ] || die "no network_/wireless_ config for '$dev'"

# ---- secrets
SECRETS=${HAASMESH_SECRETS:-$HOME/.haasmesh-secrets}
[ -r "$SECRETS" ] || die "secrets file $SECRETS not found (see header of this script)"
MESH_KEY=; AP_KEY=
. "$SECRETS"
for v in MESH_KEY AP_KEY; do
  eval val=\$$v
  [ -n "$val" ] || die "$v is empty in $SECRETS"
  [ "${#val}" -ge 8 ] && [ "${#val}" -le 63 ] || die "$v must be 8-63 characters"
  case "$val" in *"'"*|*[![:print:]]*) die "$v may only contain printable characters and no quote (')";; esac
  case "$val" in *CHANGE_ME*|*__*KEY__*) die "$v still looks like a placeholder";; esac
done
export MESH_KEY AP_KEY

# ---- files/ overlay
rm -rf files
mkdir -p files/etc
cp -r $H/etc/* files/etc/
# only this device's configs belong on the node
rm -f files/etc/config/diffconfig_* files/etc/config/network_* files/etc/config/wireless_*
cp $H/etc/config/network_$dev files/etc/config/network
cp $H/etc/config/wireless_$dev files/etc/config/wireless
# literal (no sed escaping issues) placeholder substitution
awk '
  function rep(s, tok, val,   i) { while ((i = index(s, tok))) s = substr(s,1,i-1) val substr(s,i+length(tok)); return s }
  { $0 = rep($0, "__MESH_KEY__", ENVIRON["MESH_KEY"]); $0 = rep($0, "__AP_KEY__", ENVIRON["AP_KEY"]); print }
' files/etc/config/wireless > files/etc/config/wireless.new && mv files/etc/config/wireless.new files/etc/config/wireless
if grep -q '__[A-Z_]*_KEY__' files/etc/config/wireless; then die "unreplaced secret placeholder left in wireless config"; fi

mkdir -p files/root; cp -r $H/script files/root/
mkdir -p files/usr/lib/lua/luci/controller/myapp; cp $H/haas_mesh_tab.lua files/usr/lib/lua/luci/controller/myapp/
mkdir -p files/usr/lib/lua/luci/view/myapp; cp $H/monitor_tab.htm files/usr/lib/lua/luci/view/myapp/
mkdir -p files/www/cgi-bin; cp $H/newhaasnode files/www/cgi-bin/
cp -r $H/springy files/www/
cp -r $H/node_modules files/www/
cp $H/dotbottom.html $H/dottop.html files/www/
cp $H/index.html files/www/
mkdir -p files/lib/upgrade/keep.d; cp $H/keep.d/ssh files/lib/upgrade/keep.d/
date > files/etc/config/sysupgrade.version.txt   # compared by script/updatefirmware.sh

if grep -q CHANGE_ME files/etc/haasmesh/firmware.pub 2>/dev/null; then
  echo "WARNING: etc/haasmesh/firmware.pub is still the placeholder; nodes built now cannot self-update firmware." >&2
fi

# ---- .config
case " $COMMON_DEVICES " in
  *" $dev "*)
    cat $H/etc/config/diffconfig_common $H/etc/config/diffconfig_$dev > .config
    make defconfig
    # fail if OpenWrt silently dropped anything we asked for
    bad=0
    for f in common $dev; do
      grep -E '^(CONFIG_[A-Za-z0-9_.+-]+=[ym]|# CONFIG_[A-Za-z0-9_.+-]+ is not set)$' $H/etc/config/diffconfig_$f | while read -r line; do
        grep -qxF "$line" .config || echo "DROPPED: $line"
      done
    done > /tmp/haasmesh-dropped.$$
    if [ -s /tmp/haasmesh-dropped.$$ ]; then cat /tmp/haasmesh-dropped.$$; rm -f /tmp/haasmesh-dropped.$$; die "requested options were not honored by make defconfig"; fi
    rm -f /tmp/haasmesh-dropped.$$
    echo "OK: .config for $dev has every requested option."
    ;;
  *) echo "Note: '$dev' has no managed diffconfig; select its target/packages yourself (menuconfig) or append $H/etc/config/diffconfig_$dev." ;;
esac
