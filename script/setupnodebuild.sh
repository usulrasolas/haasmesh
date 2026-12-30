#!/bin/sh
# Prepare an OpenWrt build tree for one haasmesh device.
#
#   cd openwrt
#   export HAASMESH_VERSION=$(date -u +%Y%m%d%H%M)      # ONE value for every device of a release
#   haasmesh/script/setupnodebuild.sh [--publish] <rt3200|luma|ea8300|ew72|r4s>
#   make -j$(nproc)                               # with --publish: make -j$(nproc) EXTRA_IMAGE_NAME=release
#
# Two kinds of image:
#   (default)   LOCAL image: your real Wi-Fi secrets are baked in. Use it for the first flash
#               (sysupgrade -n). NEVER upload it anywhere: anyone who gets the file can read the keys.
#   --publish   RELEASE image: the secret placeholders stay unfilled and every radio is disabled
#               in the built-in defaults. Only for self-updates (script/updatefirmware.sh keeps the
#               node's own config). Safe to upload. A factory reset of a node running it leaves
#               Wi-Fi off: re-flash a LOCAL image by wire to bring it back.
#
# Secrets (never in git) come from a file OUTSIDE this repo, default ~/.haasmesh-secrets,
# or the path in $HAASMESH_SECRETS. It is a shell fragment with two lines:
#   MESH_KEY='mesh SAE passphrase, 8-63 chars'
#   AP_KEY='initial access-point WPA2 passphrase, 8-63 chars'
# Quote characters (') are not allowed in either value.
#
# Wired hub devices (r4s) have no radio: they need no secrets file, get no wireless config, and
# ship as the hub (192.168.2.1, DHCP on) instead of as a "new node" that looks for a parent.
# Per-device extras:  haasmesh/device/<dev>/     is copied over files/ (image contents)
#                     haasmesh/buildpatch/<dev>/ is copied over the OpenWrt tree (source patches)
set -e
H=haasmesh
COMMON_DEVICES="rt3200 luma ea8300 ew72 r4s"
WIRED_HUB_DEVICES="r4s"
# LuCI feed commit this repo was reviewed against (security fixes newer than the v25.12.7 pin)
LUCI_PIN=${HAASMESH_LUCI_PIN:-1d5ca2b3b30b378cb4147f9c0cb4d827e5bf7473}
die() { echo "setupnodebuild: $*" >&2; exit 1; }

publish=0
if [ "$1" = "--publish" ]; then publish=1; shift; fi
dev=$1
[ -n "$dev" ] || die "usage: $0 [--publish] <device>   (run from the openwrt directory)"
[ -d "$H/etc/config" ] || die "run from the openwrt directory that contains $H/"
wired=0
case " $WIRED_HUB_DEVICES " in *" $dev "*) wired=1;; esac
[ -f "$H/etc/config/network_$dev" ] || die "no network_ config for '$dev'"
[ $wired -eq 1 ] || [ -f "$H/etc/config/wireless_$dev" ] || die "no wireless_ config for '$dev'"

# ---- LuCI feed must be at the reviewed commit (README, "Building images")
if [ -z "$HAASMESH_SKIP_LUCI_PIN" ] && [ -e feeds/luci/.git ]; then
  have=$(git -C feeds/luci rev-parse HEAD 2>/dev/null)
  [ "$have" = "$LUCI_PIN" ] || die "LuCI feed is at ${have:-unknown}, expected $LUCI_PIN (see README; HAASMESH_SKIP_LUCI_PIN=1 overrides)"
fi

# ---- release version: must be identical for every device of one release
if [ -z "$HAASMESH_VERSION" ]; then
  HAASMESH_VERSION=$(date -u +%Y%m%d%H%M)
  echo "WARNING: HAASMESH_VERSION not set; using $HAASMESH_VERSION. Builds of other devices would get a different version." >&2
fi
case "$HAASMESH_VERSION" in
  [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) ;;
  *) die "HAASMESH_VERSION must be exactly 12 digits, e.g. \$(date -u +%Y%m%d%H%M)";;
esac

# ---- secrets (local images of devices with a radio only)
if [ $publish -eq 0 ] && [ $wired -eq 0 ]; then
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
fi

# ---- files/ overlay
rm -rf files
mkdir -p files/etc
cp -r $H/etc/* files/etc/
# only this device's configs belong on the node
rm -f files/etc/config/diffconfig_* files/etc/config/network_* files/etc/config/wireless_*
cp $H/etc/config/network_$dev files/etc/config/network
if [ $wired -eq 1 ]; then
  :   # no radio: no wireless config, no secrets, nothing to switch off
elif [ $publish -eq 0 ]; then
  cp $H/etc/config/wireless_$dev files/etc/config/wireless
  # literal (no sed escaping issues) placeholder substitution
  awk '
    function rep(s, tok, val,   i) { while ((i = index(s, tok))) s = substr(s,1,i-1) val substr(s,i+length(tok)); return s }
    { $0 = rep($0, "__MESH_KEY__", ENVIRON["MESH_KEY"]); $0 = rep($0, "__AP_KEY__", ENVIRON["AP_KEY"]); print }
  ' files/etc/config/wireless > files/etc/config/wireless.new && mv files/etc/config/wireless.new files/etc/config/wireless
  if grep -q '__[A-Z_]*_KEY__' files/etc/config/wireless; then die "unreplaced secret placeholder left in wireless config"; fi
else
  cp $H/etc/config/wireless_$dev files/etc/config/wireless
  grep -q '__MESH_KEY__' files/etc/config/wireless || die "publish build is missing its placeholders (would a real key be inside?)"
  # The placeholders are valid 8+ character passphrases that anyone can read in this repo. An update keeps
  # the node's own wireless config, so this file is only ever used after a factory reset. Ship it with every
  # radio off, so a reset node does not open an access point with a publicly known key.
  awk '{ print } /^config wifi-device/ { print "\toption disabled\t\0471\047" }' files/etc/config/wireless > files/etc/config/wireless.new \
    && mv files/etc/config/wireless.new files/etc/config/wireless
  nradio=$(grep -c '^config wifi-device' files/etc/config/wireless)
  noff=$(grep -c "option disabled.*1" files/etc/config/wireless)
  [ "$nradio" -ge 1 ] && [ "$nradio" -eq "$noff" ] || die "could not disable every radio in the publish build ($noff of $nradio)"
fi

# a freshly flashed node must not hand out DHCP leases until lookforparent.sh knows it is the hub
# (stock lan DHCP is on; lookforparent.sh removes 'ignore' on the hub and sets it on nodes).
# A wired hub IS the hub from the first boot, so it keeps the stock file; its first-boot script sets the range.
if [ $wired -eq 0 ]; then
DHCP_STOCK=package/network/services/dnsmasq/files/dhcp.conf
[ -f $DHCP_STOCK ] || die "cannot find stock $DHCP_STOCK (is this an OpenWrt tree?)"
awk '
  { print }
  /^config dhcp[ \t]+.?lan.?[ \t]*$/ { print "\toption ignore\t1"; done=1 }
  END { if (!done) exit 1 }
' $DHCP_STOCK > files/etc/config/dhcp || die "stock dhcp config has no lan stanza to patch"
grep -q "option ignore" files/etc/config/dhcp || die "failed to add DHCP ignore to lan"
fi

mkdir -p files/root; cp -r $H/script files/root/
mkdir -p files/usr/lib/lua/luci/controller/myapp; cp $H/haas_mesh_tab.lua files/usr/lib/lua/luci/controller/myapp/
mkdir -p files/usr/lib/lua/luci/view/myapp; cp $H/monitor_tab.htm files/usr/lib/lua/luci/view/myapp/
mkdir -p files/www/cgi-bin; cp $H/newhaasnode files/www/cgi-bin/
cp -r $H/springy files/www/
cp -r $H/node_modules files/www/
cp $H/dotbottom.html $H/dottop.html files/www/
cp $H/index.html files/www/
mkdir -p files/lib/upgrade/keep.d; cp $H/keep.d/ssh files/lib/upgrade/keep.d/
# The version file must NOT be under /etc/config: sysupgrade keeps that directory, so the old
# version would survive every update and the node would re-flash the same release forever.
mkdir -p files/etc/haasmesh
echo "$HAASMESH_VERSION" > files/etc/haasmesh/version                # compared by script/updatefirmware.sh
echo "$HAASMESH_VERSION" > haasmesh-version.txt                      # feed this file to script/signrelease.sh

# per-device image contents and OpenWrt source patches
[ ! -d "$H/device/$dev" ] || cp -r "$H/device/$dev/." files/
if [ -d "$H/buildpatch/$dev" ]; then cp -r "$H/buildpatch/$dev/." . ; echo "Applied source patches from $H/buildpatch/$dev"; fi

if grep -q CHANGE_ME files/etc/haasmesh/firmware.pub 2>/dev/null; then
  echo "WARNING: etc/haasmesh/firmware.pub is still the placeholder; nodes built now cannot self-update firmware." >&2
fi

# ---- .config
case " $COMMON_DEVICES " in
  *" $dev "*)
    cat $H/etc/config/diffconfig_common $H/etc/config/diffconfig_$dev > .config
    make defconfig
    # fail if OpenWrt silently dropped anything we asked for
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
if [ $publish -eq 1 ]; then echo "RELEASE image ($HAASMESH_VERSION): placeholders kept, radios off by default, safe to publish; flash only with config kept."
  echo "Build it with:  make -j\$(nproc) EXTRA_IMAGE_NAME=release   (signrelease.sh only accepts files named ...-release-...)"
elif [ $wired -eq 1 ]; then echo "LOCAL image ($HAASMESH_VERSION): this device has no radio, so no Wi-Fi keys are inside. Publish only --publish builds all the same."
else echo "LOCAL image ($HAASMESH_VERSION): secrets are baked in. Do NOT upload this image."; fi
