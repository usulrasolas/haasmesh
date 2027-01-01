#!/bin/sh
# Prepare an OpenWrt build tree for one haasmesh device.
#
#   cd openwrt
#   export HAASMESH_VERSION=$(date -u +%Y%m%d%H%M)      # ONE value for every device of a release
#   haasmesh/script/setupnodebuild.sh [--publish] <rt3200|rt3200mesh|luma|lumamesh|ea8300|ew72|r4s>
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
# Optional presets in the same file, so a flashed node needs nothing typed on it (local images only):
#   ROOT_PW='root password, 8+ chars'        stored as a hash; set on first boot if root has none
#   SSH_PUBKEY='ssh-ed25519 AAAA... you'     your own public key, authorised on every node
#   RECOVERY_PUBKEY='ssh-ed25519 AAAA... r'  a second owner key kept OFFLINE (USB stick in a drawer): the way back in if the first is lost
#   WATCH_PUBKEY='ssh-ed25519 AAAA... w'     read-only key for an assistant: it can only run script/watch.sh
# A node built with SSH_PUBKEY takes no SSH passwords (keys only) and can be locked down (script/lockdown.sh).
# HAASMESH_NODE_PASSWORD_SSH=1 in the environment keeps SSH passwords on nodes. The hub always keeps them.
#   AP_SSID='Wi-Fi name, up to 32 chars'     used by a node once it has joined (default HaasMeshWifi)
#   TIMEZONE='America/Chicago'               zone name as in /usr/share/zoneinfo
# A mesh-management SSH key is created once at ~/.haasmesh-meshkey (or $HAASMESH_MESHKEY): its public
# half is authorised on every node, its private half goes into the hub image only.
#
# Look: images carry the synthwave theme (theme/). HAASMESH_THEME=0 in the environment builds a plain one.
#
# Wired hub devices (r4s) have no radio: they need no Wi-Fi keys (only ROOT_PW), get no wireless config, and
# ship as the hub (192.168.2.1, DHCP on) instead of as a "new node" that looks for a parent.
# Per-device extras:  haasmesh/device/<dev>/     is copied over files/ (image contents)
#                     haasmesh/buildpatch/<dev>/ is copied over the OpenWrt tree (source patches)
set -e
H=haasmesh
COMMON_DEVICES="rt3200 rt3200mesh luma lumamesh ea8300 ew72 r4s"
WIRED_HUB_DEVICES="r4s"
# LuCI feed commit this repo was reviewed against (security fixes newer than the v25.12.7 pin)
LUCI_PIN=${HAASMESH_LUCI_PIN:-1d5ca2b3b30b378cb4147f9c0cb4d827e5bf7473}
die() { echo "setupnodebuild: $*" >&2; exit 1; }

# Files in the image must not inherit a strict umask from the build shell (secret files are tightened below).
umask 022
[ -d "$H/etc/config" ] || die "run from the openwrt directory that contains $H/"
# Whatever happens next, no overlay from an earlier run may survive: a failed or refused run followed
# by "make" would otherwise build an image from the previous run's files, keys included.
rm -rf files
publish=0
if [ "$1" = "--publish" ]; then publish=1; shift; fi
# exactly one build name, and --publish only in front of it: "rt3200 --publish" must not build a local image
[ $# -eq 1 ] || die "usage: $0 [--publish] <device>   (run from the openwrt directory; --publish goes BEFORE the device)"
dev=$1
case "$dev" in -*) die "usage: $0 [--publish] <device>   (unknown option '$dev')";; esac
# A build name can be a variant of a device: same hardware, packages and ports, different radio role.
#   rt3200mesh = the one RT3200 that keeps the Wi-Fi mesh (wireless_rt3200mesh); everything else from rt3200.
#   lumamesh   = a Luma with no backhaul cable, which can only join over the Wi-Fi mesh; everything else from luma.
base=$dev
case "$dev" in rt3200mesh) base=rt3200;; lumamesh) base=luma;; esac
if [ $publish -eq 1 ] && [ "$base" != "$dev" ]; then
  die "there is one release image per board: use --publish $base (an update keeps each unit's own wireless config, so a $dev unit stays one)"
fi
wired=0
case " $WIRED_HUB_DEVICES " in *" $dev "*) wired=1;; esac
[ -f "$H/etc/config/network_$base" ] || die "no network_ config for '$base'"
[ $wired -eq 1 ] || [ -f "$H/etc/config/wireless_$dev" ] || die "no wireless_ config for '$dev'"

case "${HAASMESH_THEME:-1}" in 1|on) theme=1;; 0|off) theme=0;; *) die "HAASMESH_THEME must be 1 (default) or 0 (plain look)";; esac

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

# ---- secrets and presets (local images only)
MESH_KEY=; AP_KEY=; ROOT_PW=; SSH_PUBKEY=; RECOVERY_PUBKEY=; WATCH_PUBKEY=; AP_SSID=; TIMEZONE=; TZRULE=
MESHKEY=${HAASMESH_MESHKEY:-$HOME/.haasmesh-meshkey}
if [ $publish -eq 0 ]; then
  SECRETS=${HAASMESH_SECRETS:-$HOME/.haasmesh-secrets}
  case "$SECRETS" in */*) ;; *) SECRETS="./$SECRETS";; esac
  if [ -r "$SECRETS" ]; then . "$SECRETS" || die "the secrets file $SECRETS did not load (a line in it failed)"
  elif [ -n "$HAASMESH_SECRETS" ]; then die "secrets file $SECRETS (from HAASMESH_SECRETS) cannot be read"
  elif [ $wired -eq 0 ]; then die "secrets file $SECRETS not found (see header of this script)"; fi
  if [ $wired -eq 0 ]; then
    for v in MESH_KEY AP_KEY; do
      eval val=\$$v
      [ -n "$val" ] || die "$v is empty in $SECRETS"
      [ "${#val}" -ge 8 ] && [ "${#val}" -le 63 ] || die "$v must be 8-63 characters"
      case "$val" in *"'"*|*[![:print:]]*) die "$v may only contain printable characters and no quote (') (a file saved with Windows line endings also triggers this)";; esac
      case "$val" in *CHANGE_ME*|*__*KEY__*) die "$v still looks like a placeholder";; esac
    done
    export MESH_KEY AP_KEY
  fi
  # A node without a root password lets ANY device on the LAN in as root: the web interface accepts any
  # password and ssh asks for none. So a local image needs ROOT_PW unless you explicitly opt out.
  if [ -z "$ROOT_PW" ]; then
    [ -n "$HAASMESH_ALLOW_NO_ROOT_PW" ] || die "ROOT_PW is not set in $SECRETS. Without it every device on the LAN can log in to this node as root. Add ROOT_PW='a long password' (or set HAASMESH_ALLOW_NO_ROOT_PW=1 to build without one)"
    echo "WARNING: building with NO ROOT PASSWORD: until you set one, any device on the LAN can log in to this node as root." >&2
  fi
  # optional presets
  if [ -n "$ROOT_PW" ]; then
    [ "${#ROOT_PW}" -ge 8 ] || die "ROOT_PW must be at least 8 characters"
    case "$ROOT_PW" in *[![:print:]]*) die "ROOT_PW may only contain printable characters";; esac
    command -v openssl >/dev/null 2>&1 || die "ROOT_PW needs openssl on the build host"
  fi
  if [ -n "$SSH_PUBKEY" ]; then
    [ "$(printf '%s\n' "$SSH_PUBKEY" | wc -l)" -eq 1 ] || die "SSH_PUBKEY must be a single line (one public key)"
    case "$SSH_PUBKEY" in *PRIVATE*) die "SSH_PUBKEY holds a PRIVATE key; put the .pub line there";; esac
    case "$SSH_PUBKEY" in "ssh-ed25519 "?*|"ssh-rsa "?*|"ecdsa-sha2-"?*" "?*) ;; *) die "SSH_PUBKEY must be one public key line (ssh-ed25519 ..., ssh-rsa ... or ecdsa-sha2-...)";; esac
  fi
  for kv in "RECOVERY_PUBKEY=$RECOVERY_PUBKEY" "WATCH_PUBKEY=$WATCH_PUBKEY"; do
    kn=${kv%%=*}; k=${kv#*=}; [ -n "$k" ] || continue
    [ -n "$SSH_PUBKEY" ] || die "$kn needs SSH_PUBKEY as well (the owner key comes first)"
    [ "$(printf '%s\n' "$k" | wc -l)" -eq 1 ] || die "$kn must be a single line (one public key)"
    case "$k" in *PRIVATE*) die "$kn holds a PRIVATE key; put the .pub line there";; esac
    case "$k" in "ssh-ed25519 "?*|"ssh-rsa "?*|"ecdsa-sha2-"?*" "?*) ;; *) die "$kn must be one public key line";; esac
    [ "$(echo "$k" | cut -d' ' -f2)" != "$(echo "$SSH_PUBKEY" | cut -d' ' -f2)" ] || die "$kn must be a DIFFERENT key from SSH_PUBKEY"
  done
  if [ -n "$RECOVERY_PUBKEY" ] && [ -n "$WATCH_PUBKEY" ]; then
    [ "$(echo "$RECOVERY_PUBKEY" | cut -d' ' -f2)" != "$(echo "$WATCH_PUBKEY" | cut -d' ' -f2)" ] || die "WATCH_PUBKEY must differ from RECOVERY_PUBKEY"
  fi
  if [ -n "$AP_SSID" ]; then
    [ "${#AP_SSID}" -le 32 ] || die "AP_SSID must be at most 32 characters"
    case "$AP_SSID" in *"'"*|*[![:print:]]*) die "AP_SSID may only contain printable characters and no quote (')";; esac
  fi
  if [ -n "$TIMEZONE" ]; then
    case "$TIMEZONE" in *..*|/*|*[!A-Za-z0-9_+/-]*) die "TIMEZONE must be a zone name such as America/Chicago";; esac
    [ -f "/usr/share/zoneinfo/$TIMEZONE" ] || die "unknown TIMEZONE '$TIMEZONE' (no /usr/share/zoneinfo/$TIMEZONE on this machine)"
    TZRULE=$(tail -n 1 "/usr/share/zoneinfo/$TIMEZONE")
    case "$TZRULE" in ""|*[!A-Za-z0-9\<\>+,./:-]*) die "cannot read the time zone rule of $TIMEZONE";; esac
  fi
  # mesh-management key: lets the hub run commands on every node (monitor tab) without setpasswds.sh.
  # Made once, kept next to the secrets file, never in the repo.
  # An existing private key is NEVER replaced: the nodes already flashed trust only that one.
  command -v ssh-keygen >/dev/null 2>&1 || die "ssh-keygen is needed for the mesh-management key (install openssh-client)"
  if [ ! -s "$MESHKEY" ]; then
    [ ! -e "$MESHKEY.pub" ] || die "$MESHKEY.pub exists but $MESHKEY is missing: restore the private key, or remove the .pub to start a new one (old nodes will not trust it)"
    ssh-keygen -q -t rsa -b 3072 -N "" -C "haasmesh hub" -f "$MESHKEY" || die "could not create $MESHKEY"
    echo "Created the mesh-management key $MESHKEY (keep it private and back it up; every local image trusts it)."
  elif [ ! -s "$MESHKEY.pub" ]; then
    chmod 600 "$MESHKEY"
    ssh-keygen -y -P "" -f "$MESHKEY" > "$MESHKEY.pub" || die "could not read $MESHKEY to rebuild $MESHKEY.pub"
    echo "Rebuilt $MESHKEY.pub from the existing private key."
  fi
  chmod 600 "$MESHKEY"
  # the hub uses this key unattended, so it must have no passphrase
  ssh-keygen -y -P "" -f "$MESHKEY" >/dev/null 2>&1 || die "$MESHKEY is protected by a passphrase (or unreadable); the hub could not use it. Remove the passphrase: ssh-keygen -p -f $MESHKEY"
fi

# ---- files/ overlay
mkdir -p files/etc
cp -r $H/etc/* files/etc/
# only this device's configs belong on the node
rm -f files/etc/config/diffconfig_* files/etc/config/network_* files/etc/config/wireless_*
cp $H/etc/config/network_$base files/etc/config/network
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
  grep -q '__AP_KEY__' files/etc/config/wireless || die "publish build is missing its placeholders (would a real key be inside?)"
  # every key in a release image must be a placeholder
  if grep -E "^[[:space:]]*option[[:space:]]+key[[:space:]]" files/etc/config/wireless | grep -qvE "'__(MESH|AP)_KEY__'[[:space:]]*$"; then
    rm -rf files; die "the wireless config for '$dev' holds a real key; a release image may only hold the placeholders"
  fi
  # The placeholders are valid 8+ character passphrases that anyone can read in this repo. An update keeps
  # the node's own wireless config, so this file is only ever used after a factory reset. Ship it with every
  # radio off, so a reset node does not open an access point with a publicly known key.
  awk '{ print } /^config wifi-device/ { print "\toption disabled\t\0471\047" }' files/etc/config/wireless > files/etc/config/wireless.new \
    && mv files/etc/config/wireless.new files/etc/config/wireless
  nradio=$(grep -c '^config wifi-device' files/etc/config/wireless)
  noff=$(grep -c "option disabled.*1" files/etc/config/wireless)
  [ "$nradio" -ge 1 ] && [ "$nradio" -eq "$noff" ] || die "could not disable every radio in the publish build ($noff of $nradio)"
fi

# a node must never hand out DHCP leases: only the hub (R4S) does
# (stock lan DHCP is on; a node keeps 'ignore'; the R4S enables DHCP in its own first-boot script).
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
# lockdown: re-applied before the network on every boot (etc/init.d/haaslock)
mkdir -p files/etc/init.d files/etc/rc.d; cp $H/etc/init.d/haaslock files/etc/init.d/; chmod 755 files/etc/init.d/haaslock
ln -sf ../init.d/haaslock files/etc/rc.d/S11haaslock
mkdir -p files/usr/lib/lua/luci/controller/myapp; cp $H/haas_mesh_tab.lua files/usr/lib/lua/luci/controller/myapp/
mkdir -p files/usr/lib/lua/luci/view/myapp; cp $H/monitor_tab.htm files/usr/lib/lua/luci/view/myapp/
mkdir -p files/www/cgi-bin; cp $H/newhaasnode files/www/cgi-bin/
cp -r $H/springy files/www/
cp -r $H/node_modules files/www/
cp $H/dotbottom.html $H/dottop.html files/www/
cp $H/index.html files/www/
mkdir -p files/lib/upgrade/keep.d; cp $H/keep.d/ssh files/lib/upgrade/keep.d/
# the look: applied, or cleaned up, on first boot by script/theme.sh (uci-defaults/85-haasmesh-theme)
if [ $theme -eq 1 ]; then mkdir -p files/usr/share/haasmesh; cp -r $H/theme files/usr/share/haasmesh/
else mkdir -p files/etc/haasmesh; echo off > files/etc/haasmesh/theme; fi
# The version file must NOT be under /etc/config: sysupgrade keeps that directory, so the old
# version would survive every update and the node would re-flash the same release forever.
mkdir -p files/etc/haasmesh
echo "$HAASMESH_VERSION" > files/etc/haasmesh/version                # compared by script/updatefirmware.sh
echo "$HAASMESH_VERSION" > haasmesh-version.txt                      # feed this file to script/signrelease.sh

# image contents for every device, then per-device ones, then OpenWrt source patches
[ ! -d "$H/device/common" ] || cp -r "$H/device/common/." files/
[ ! -d "$H/device/$dev" ] || cp -r "$H/device/$dev/." files/

# ---- presets (local images only): what would otherwise be typed on each node after flashing.
# first-boot handling: device/common/etc/uci-defaults/80-haasmesh-preset and script/apssid.sh
if [ $publish -eq 0 ]; then
  umask_old=$(umask); umask 077
  mkdir -p files/etc/dropbear
  WOPT='no-port-forwarding,no-agent-forwarding,no-X11-forwarding,no-pty,command="/root/script/watch.sh"'   # as in script/lockdown.sh
  { [ -z "$SSH_PUBKEY" ] || printf '%s\n' "$SSH_PUBKEY"; [ -z "$RECOVERY_PUBKEY" ] || printf '%s\n' "$RECOVERY_PUBKEY"
    cat "$MESHKEY.pub"; [ -z "$WATCH_PUBKEY" ] || printf '%s %s\n' "$WOPT" "$WATCH_PUBKEY"; } > files/etc/dropbear/authorized_keys
  # lockdown (script/lockdown.sh): who is the owner, who is the hub, who may only watch
  mkdir -p files/etc/haasmesh/keys; chmod 700 files/etc/haasmesh/keys
  cp "$MESHKEY.pub" files/etc/haasmesh/keys/mgmt
  [ -z "$WATCH_PUBKEY" ] || printf '%s\n' "$WATCH_PUBKEY" > files/etc/haasmesh/keys/watch
  if [ -n "$SSH_PUBKEY" ]; then
    { printf '%s\n' "$SSH_PUBKEY"; [ -z "$RECOVERY_PUBKEY" ] || printf '%s\n' "$RECOVERY_PUBKEY"; } > files/etc/haasmesh/keys/owner
    [ $wired -eq 1 ] || [ -n "$HAASMESH_NODE_PASSWORD_SSH" ] || : > files/etc/haasmesh/keys-only
    [ -n "$RECOVERY_PUBKEY" ] || echo "NOTE: no RECOVERY_PUBKEY. If the owner key is lost, the way back in to a node is its reset button." >&2
  else
    echo "NOTE: no SSH_PUBKEY: these units keep password login and lockdown is not available on them." >&2
  fi
  [ $wired -eq 0 ] || : > files/etc/haasmesh/keys/password-login
  chmod 600 files/etc/haasmesh/keys/*
  chmod 700 files/etc/dropbear; chmod 600 files/etc/dropbear/authorized_keys
  if [ $wired -eq 1 ]; then      # the hub holds the private half
    mkdir -p files/root/.ssh; chmod 700 files/root/.ssh
    cp "$MESHKEY" files/root/.ssh/id_rsa; cp "$MESHKEY.pub" files/root/.ssh/id_rsa.pub
    chmod 600 files/root/.ssh/id_rsa
  fi
  if [ -n "$ROOT_PW" ]; then
    printf '%s\n' "$ROOT_PW" | openssl passwd -6 -stdin > files/etc/haasmesh/rootpw.hash || die "could not hash ROOT_PW"
    grep -q '^\$6\$' files/etc/haasmesh/rootpw.hash || die "openssl did not produce a SHA-512 password hash"
    chmod 600 files/etc/haasmesh/rootpw.hash
  fi
  umask "$umask_old"
  [ -z "$AP_SSID" ] || printf '%s\n' "$AP_SSID" > files/etc/haasmesh/ap_ssid
  [ -z "$TIMEZONE" ] || printf '%s\n%s\n' "$TIMEZONE" "$TZRULE" > files/etc/haasmesh/timezone
fi
if [ -d "$H/buildpatch/$base" ]; then cp -r "$H/buildpatch/$base/." . ; echo "Applied source patches from $H/buildpatch/$base"; fi

if grep -q CHANGE_ME files/etc/haasmesh/firmware.pub 2>/dev/null; then
  echo "WARNING: etc/haasmesh/firmware.pub is still the placeholder; nodes built now cannot self-update firmware." >&2
fi

# ---- .config
case " $COMMON_DEVICES " in
  *" $dev "*)
    cat $H/etc/config/diffconfig_common $H/etc/config/diffconfig_$base > .config
    if [ $publish -eq 0 ]; then
      # Mark LOCAL images in their FILE NAME, from inside the build configuration. signrelease.sh refuses
      # the mark, so a local image cannot be packaged for publishing even if "make" is given the release name.
      rev=$(./scripts/getver.sh 2>/dev/null) || rev=""
      [ -n "$rev" ] || rev=unknown
      printf 'CONFIG_IMAGEOPT=y\nCONFIG_VERSIONOPT=y\nCONFIG_VERSION_CODE="%s-local-keys-inside"\nCONFIG_VERSION_CODE_FILENAMES=y\n' "$rev" >> .config
    fi
    make defconfig
    if [ $publish -eq 0 ]; then
      grep -q '^CONFIG_VERSION_CODE=".*local-keys-inside"$' .config && grep -qx 'CONFIG_VERSION_CODE_FILENAMES=y' .config \
        || die "could not mark this local build in its image file names (OpenWrt dropped the option)"
    fi
    # fail if OpenWrt silently dropped anything we asked for
    for f in common $base; do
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
elif [ $wired -eq 1 ]; then echo "LOCAL image ($HAASMESH_VERSION): holds the mesh-management PRIVATE KEY (root on every node) and any root password hash. Do NOT upload this image; treat its SD card the same way."
else echo "LOCAL image ($HAASMESH_VERSION): secrets are baked in. Do NOT upload this image."; fi
