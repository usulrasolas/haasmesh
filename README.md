# haasmesh
Scripts and other files for the Haas Mesh OpenWRT system

Documentation: https://tinyurl.com/MaxwellMeshDoc

eBay: https://www.ebay.com/sch/i.html?_nkw=maxwell+mesh+wifi

## Building images (OpenWrt 25.12)

Reflashing an existing mesh? Follow [RUNBOOK.md](RUNBOOK.md).

Supported devices: `rt3200` (Belkin RT3200 / Linksys E8450 UBI), `luma` (Luma WRTQ-329ACN), `ea8300` (Linksys EA8300), `ew72` (COMFAST CF-EW72).
The other `etc/config/*_<device>` files are from older releases and are not maintained for 25.12.

Wired layout (every device can carry batman-adv backhaul over Ethernet):

| Device | Backhaul (to switch / other node) | Wired clients (in br-lan) | WAN |
|---|---|---|---|
| rt3200 | lan3, lan4 | lan1, lan2 | wan |
| ea8300 | lan1, lan2 (confirm on the first unit) | lan3, lan4 | wan |
| luma | lan, wan (both) | none, Wi-Fi only | none |
| ew72 | eth0 (PoE / uplink) | eth1 | none |

Port roles are the `bat_eth*` sections and the `br-lan` ports list in `etc/config/network_<device>`.

One time: put your Wi-Fi secrets in a file OUTSIDE this repo (never commit it):
<pre>
printf "MESH_KEY='mesh passphrase, 8-63 characters'\nAP_KEY='initial access-point passphrase, 8-63 characters'\n" > ~/.haasmesh-secrets
chmod 600 ~/.haasmesh-secrets
</pre>
The committed `wireless_*` files only contain the placeholders `__MESH_KEY__` and `__AP_KEY__`.

Build:
<pre>
git clone https://git.openwrt.org/openwrt/openwrt.git; cd openwrt
git checkout v25.12.7
./scripts/feeds update -a; ./scripts/feeds install -a
git clone https://github.com/usulrasolas/haasmesh.git
haasmesh/script/setupnodebuild.sh rt3200     # or luma | ea8300 | ew72
make download; make -j$(nproc)
ls bin/targets/*/*/*sysupgrade*
</pre>
`setupnodebuild.sh` builds the `files/` overlay (placeholders replaced by your secrets), assembles `.config` from
`etc/config/diffconfig_common` + `diffconfig_<device>`, runs `make defconfig`, and stops with an error if OpenWrt dropped any requested option.
If `make` reports the CF-EW72 image is too big, see the comment in `etc/config/diffconfig_ew72`.

First flash of a node that is on an older release: use `sysupgrade -n` (settings cannot be carried across so many releases).
RT3200 units must be on the UBI layout with the 1.1.0+ bootloader, or the 25.12 image refuses to install.

Updating nodes (firmware and scripts)
<pre>
# Packages: scripts use script/pkg.sh, which picks apk (OpenWrt 25.12+) or opkg (older).
# Scripts: "Update these scripts from github" pulls HAASMESH_REPO (default usulrasolas/haasmesh).
# Firmware: nodes download a signed release from GitHub, verify it, dry-run sysupgrade -T, then flash.
</pre>

Signing firmware (one time, on your build host; needs usign: build it from https://github.com/openwrt/usign or use staging_dir/host/bin/usign)
<pre>
usign -G -c "haasmesh firmware" -s firmware.sec -p firmware.pub   # keep firmware.sec PRIVATE, never commit it
cp firmware.pub haasmesh/etc/haasmesh/firmware.pub                # baked into images by setupnodebuild.sh
</pre>

Publishing a firmware release (after each build; the version file is the one baked into the images)
<pre>
haasmesh/script/signrelease.sh firmware.sec files/etc/config/sysupgrade.version.txt \
  bin/targets/*/*/*-squashfs-sysupgrade.*
gh release create firmware --repo usulrasolas/haasmesh --notes "firmware" 2>/dev/null   # first time only
gh release upload firmware release/* --clobber --repo usulrasolas/haasmesh
</pre>
Then use "Update the firmware from GitHub release" in the monitor tab, or run script/updatefirmware.sh on a node (-n resets config).
The image for each node is chosen from its board name, so no per-device table needs editing when adding a device.
Those three packages are already in diffconfig_common.
