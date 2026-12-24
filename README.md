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

OpenWrt builds only on Linux (the package list below was dry-run tested on Ubuntu 24.04, which Lubuntu 24.04 is based on). On Windows use WSL2 Ubuntu with the repo in the Linux filesystem, not under `/mnt/c`.
`.gitattributes` keeps every script LF-ended so a Windows checkout does not break them.

Build host needs the usual OpenWrt packages plus, for the RT3200 (it builds U-Boot as part of the image), `swig`, `python3-dev`, `python3-setuptools`, `python3-pyelftools`, `bison`, `flex`, `libssl-dev`, `libgnutls28-dev`, `uuid-dev`. On Debian/Ubuntu:
<pre>
sudo apt install build-essential clang flex bison g++ gawk gcc-multilib gettext git libncurses-dev libssl-dev python3-setuptools python3-dev python3-pyelftools rsync swig unzip zlib1g-dev file wget libgnutls28-dev uuid-dev
</pre>
Build:
<pre>
git clone https://git.openwrt.org/openwrt/openwrt.git; cd openwrt
git checkout v25.12.7
./scripts/feeds update -a; ./scripts/feeds install -a
git clone https://github.com/usulrasolas/haasmesh.git
export HAASMESH_VERSION=$(date -u +%Y%m%d%H%M)   # ONE value for every device of this release
haasmesh/script/setupnodebuild.sh rt3200         # or luma | ea8300 | ew72
make download; make -j$(nproc)
ls bin/targets/*/*/*sysupgrade* bin/targets/*/*/*factory*   # the EA8300 first migration needs the factory image
</pre>

There are two kinds of image:
- **Local image** (the default): your real Wi-Fi keys are baked in. Use it for the first flash of a node. **Never upload it anywhere.** Anyone who gets the file can read the keys out of it.
- **Release image** (`setupnodebuild.sh --publish <device>`): the key placeholders stay unfilled, so it is safe to publish. Nodes only ever install it with their own config kept (see "Updating nodes").
  Its built-in defaults have every radio switched off, because the placeholders are publicly known. So a factory reset of a node that runs a release image leaves Wi-Fi off; re-flash a local image by wire to recover.
`setupnodebuild.sh` builds the `files/` overlay (placeholders replaced by your secrets), assembles `.config` from
`etc/config/diffconfig_common` + `diffconfig_<device>`, runs `make defconfig`, and stops with an error if OpenWrt dropped any requested option.
If `make` reports the CF-EW72 image is too big, see the comment in `etc/config/diffconfig_ew72`.

First flash of a node that is on an older release: use a local image with `sysupgrade -n` (settings cannot be carried across so many releases).

RT3200: the 25.12 image declares flash-layout version 2.0 (`compat_version`). `sysupgrade -T` compares that with what the running system declares and refuses with the message
"SPI-NAND flash layout changes require bootloader update. Please run the UBI installer version 1.1.0+" when they differ. Never use `-F`.
A unit that reports board `linksys,e8450` (without `-ubi`) has the old layout and is not supported by this image.

Luma (ipq40xx): the image moves the switch from swconfig to DSA (`compat_version 1.1`, "Config cannot be migrated from swconfig to DSA"). From a node on a release that
predates that, `sysupgrade -n` is required, and firmware too old to know about compat versions needs `-F -n` once (checks listed in RUNBOOK.md).

EA8300: a different and more serious case. The image declares `compat_version 2.0` because the kernel partition must grow: first `fw_setenv kernsize 500000` on the running node,
then install the **factory** image with `sysupgrade -n -F`. Do not use the sysupgrade image for that first migration.
A node on 19.07 or 21.02 cannot write a factory image at all (its upgrade code predates that format and silently writes nothing), so it must be moved to stock OpenWrt 22.03.7 first.
Full steps and stop conditions are in RUNBOOK.md section 3b. Later 25.12 to 25.12 updates need none of this.

A freshly flashed node serves no DHCP until `lookforparent.sh` finds out whether it is the hub (the build writes `dhcp.lan.ignore=1` into the image only; it is not in `etc/`, so script updates never touch it).

Updating nodes (firmware and scripts)
<pre>
# Packages: scripts use script/pkg.sh, which picks apk (OpenWrt 25.12+) or opkg (older).
# Scripts: "Update these scripts from github" pulls HAASMESH_REPO (default usulrasolas/haasmesh).
# Firmware: nodes download a signed release from GitHub, verify it, dry-run sysupgrade -T, then flash with their config kept.
#           Release versions are 12-digit timestamps; an equal or older release is ignored (FORCE=1 overrides).
#           The installed version is /etc/haasmesh/version (outside /etc/config on purpose, so each update replaces it).
</pre>

Signing firmware (one time, on your build host; needs usign: build it from https://github.com/openwrt/usign or use staging_dir/host/bin/usign)
<pre>
usign -G -c "haasmesh firmware" -s firmware.sec -p firmware.pub   # keep firmware.sec PRIVATE, never commit it
cp firmware.pub haasmesh/etc/haasmesh/firmware.pub                # then COMMIT it, before building any image
</pre>
Images only trust the key that was in the repo when they were built. A node that already holds a real key keeps it when scripts are updated (`setupnode.sh` never replaces it with the placeholder).

Publishing a firmware release. Build each device with `--publish` and the SAME `HAASMESH_VERSION`, and pass only those fresh images:
<pre>
haasmesh/script/setupnodebuild.sh --publish rt3200 && make -j$(nproc) EXTRA_IMAGE_NAME=release    # repeat for luma, ea8300, ew72
haasmesh/script/signrelease.sh firmware.sec haasmesh-version.txt <the four fresh *-release-*-squashfs-sysupgrade.* files>
gh release create firmware --repo usulrasolas/haasmesh --notes "firmware" 2>/dev/null   # first time only
gh release upload firmware release/* --clobber --repo usulrasolas/haasmesh
</pre>
`EXTRA_IMAGE_NAME=release` puts `-release-` into the image file names. Local and release images otherwise have identical names, and `signrelease.sh` refuses any file without that mark, so a local image (Wi-Fi keys inside) cannot be packaged by mistake.
`signrelease.sh` also refuses duplicate boards (stale images), unsafe file names, a version that is not 12 digits, a placeholder public key, and a secret key that does not match the committed public key.
Then use "Update the firmware from GitHub release" in the monitor tab, or run script/updatefirmware.sh on a node. It always keeps the node's config.
The image for each node is chosen from its board name, so no per-device table needs editing when adding a device.
`usign`, `wget-ssl` and `ca-bundle` are already in diffconfig_common.

Security model (what the signature does and does not protect)
- Protects: firmware images. Nodes install only images whose checksum list is signed by your offline key, never an older release, and only for their own board.
- Does not protect: the script updater. "Update these scripts from github" runs the repository's `master` as root on every node, unsigned. Whoever controls the GitHub account controls the nodes. Turn on 2FA and keep `firmware.sec` off GitHub and off the build server.
- The Wi-Fi keys that were committed before this change are still in git history: treat them as public and use new ones.
