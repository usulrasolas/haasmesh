# haasmesh

Firmware configuration and scripts that turn a mixed set of OpenWrt routers into one self-managing mesh: batman-adv over Ethernet
and 802.11s Wi-Fi, one gateway, one managed switch, and a web page on every node to watch and control the whole thing.

This is a fork of [drandyhaas/haasmesh](https://github.com/drandyhaas/haasmesh) (upstream documentation:
https://tinyurl.com/MaxwellMeshDoc), rebuilt for **OpenWrt 25.12.7** and for one particular site: a house, a barn and a garage/shed.

**Status:** every image builds and the test suite passes. Nothing here has run on the real hardware yet; the items that only
hardware can prove are listed in [docs/DEVICE-REPORT.md](docs/DEVICE-REPORT.md) section 8 and marked **[unverified]** in the runbook.

## Where to read what

| You want to | Read |
|---|---|
| Migrate the existing mesh, unit by unit | [RUNBOOK.md](RUNBOOK.md) |
| See every device's radios, ports, channels and security settings | [docs/DEVICE-REPORT.md](docs/DEVICE-REPORT.md) |
| Know what the old mesh looked like before the migration | [docs/handoff/README.md](docs/handoff/README.md) |
| Brief a helper agent (coordinator on a PC, build and flash on a laptop) | [docs/handoff/](docs/handoff/) |
| Understand why the network is laid out this way | [docs/superpowers/specs/](docs/superpowers/specs/) |
| See what comes after the migration | [docs/ROADMAP.md](docs/ROADMAP.md) |
| Lock the network down in an emergency, or let an assistant read the logs | [docs/LOCKDOWN.md](docs/LOCKDOWN.md) |
| Build images, sign releases, run the tests | this file |

## The network in one screen

| Part | Units | Role |
|---|---|---|
| NanoPi R4S (1 GB) | 1 | Gateway, firewall, DHCP and hub at `192.168.2.1`. No radio. One trunk cable to the switch. |
| Ubiquiti EdgeSwitch 48 | 1 | VLAN 10 = LAN, VLAN 20 = mesh backhaul, kept apart. Jumbo frames for the backhaul. |
| Belkin RT3200 | 3 | House. Two keep the Wi-Fi mesh (`rt3200mesh`), one is clients-only (`rt3200`). All cabled. |
| Luma WRTQ-329ACN | 4 | House. Three cabled, clients-only (`luma`); one with no cable, mesh-only uplink (`lumamesh`). |
| COMFAST CF-EW72 (outdoor) | 3 | House, barn, garage/shed. 5 GHz carries the mesh between buildings; 2.4 GHz serves clients. |
| Linksys EA8300 (tri-band) | 2 | Barn and garage/shed, cabled to the CF-EW72 there. One 5 GHz radio for the mesh, one for clients. |

- Addresses: hub `.1`, nodes `.2` to `.17`, a freshly flashed node waits at `.19`, DHCP hands out `.20` to `.249`.
- Wi-Fi mesh on 5 GHz channel 149 (40 MHz, SAE). Clients on cabled house units use 36, 44 or 157, so they do not share air with the mesh.
- The outbuildings reach the house over the Wi-Fi mesh only. In the house, the cable is the backhaul and the mesh is the fallback.

## What this fork adds to upstream

- **OpenWrt 25.12.7** builds for seven build names, with a check that no requested option was silently dropped.
- **A wired gateway and hub** (NanoPi R4S, including a bootloader patch for the 1 GB model) and **LAN/backhaul isolation** on a managed switch.
- **Radio roles**: mesh and clients on different channels wherever a unit has a cable; mesh variants for the units that need the radio link.
- **Pre-programmed nodes**: Wi-Fi name, keys, root password, SSH key and time zone are built into the local images. Secrets never enter the repository.
- **Signed updates**: firmware and scripts are installed only from releases signed with your offline key, never an older one.
- **Whole-mesh operations that cannot half-happen**: a Wi-Fi name or key change reaches every node or none; a firmware update is
  downloaded and checked everywhere before any node flashes, the hub last.
- **Hardening**: data from other devices (alfred, DHCP names, scan results) is validated and escaped; the monitor tab needs a login,
  POST and a session token; the web interface is on HTTPS; SSH pins host keys on first contact.
- **A synthwave look** for the web interface, the monitor page, the ssh login banner and the prompt (see "Look"; [preview](docs/theme-preview/)).
- **A test suite** (`sh tests/run.sh`, 15 files) that runs on the build machine with BusyBox `ash`, the shell the nodes use.
- **Prototype, not wired in:** a channel planner that assigns channels from what the radios actually hear
  ([findings](docs/superpowers/specs/2026-12-31-channel-planner-spike.md)).

## Day to day (after the migration)

- **Monitor tab:** `https://192.168.2.N`, HaasMesh menu. The browser warns once per node about its self-made certificate.
- **Change the Wi-Fi name or password:** on the R4S, `script/setapssidpw.sh '<name>' '<password>'` (or the monitor tab). Refused while
  a known node is unreachable. Afterwards put the new values in your secrets file and rebuild the local images.
- **Update firmware:** publish a signed release (below), then "Update the firmware from GitHub release" on the R4S's monitor tab, which runs `script/updateall.sh`.
  It runs in the background; "Show progress" prints where it is.
- **Update scripts:** `script/signscripts.sh firmware.sec`, upload `scripts-release/*`, then "Update these scripts from github" (it installs the signed release, not the branch).
- **Replace or reset a node:** `script/removenode.sh <N>` on the R4S frees its number and forgets its old SSH host key.
- **If something breaks:** RUNBOOK.md section 6.

## Building images (OpenWrt 25.12)

Reflashing an existing mesh? Follow [RUNBOOK.md](RUNBOOK.md).

Supported devices: `rt3200` (Belkin RT3200 / Linksys E8450 UBI), `luma` (Luma WRTQ-329ACN), `ea8300` (Linksys EA8300), `ew72` (COMFAST CF-EW72),
`r4s` (FriendlyElec NanoPi R4S, **1 GB model only**: the wired gateway and hub; it has no radio),
plus two variants that keep the Wi-Fi mesh (see "Radio roles"): `rt3200mesh`, the same RT3200 hardware, for the one unit that keeps the mesh as fallback,
and `lumamesh`, the same Luma hardware, for a Luma with no backhaul cable.
The other `etc/config/*_<device>` files are from older releases and are not maintained for 25.12.

Wired layout (every device can carry batman-adv backhaul over Ethernet):

| Device | Backhaul (to switch / other node) | Wired clients (in br-lan) | WAN |
|---|---|---|---|
| rt3200 | lan3, lan4 | lan1, lan2 | wan |
| ea8300 | lan1, lan2 (confirm on the first unit) | lan3, lan4 | wan |
| luma | lan, wan (both) | none, Wi-Fi only | none |
| ew72 | eth0 (PoE / uplink) | eth1 | none |
| r4s | eth1, VLAN 20 tagged | eth1, VLAN 10 tagged (through the rack switch) | eth0 |

Port roles are the `bat_eth*` sections and the `br-lan` ports list in `etc/config/network_<device>`.

Radio roles (so the mesh and the 5 GHz clients do not share one channel):

| Build name | 5 GHz | 2.4 GHz |
|---|---|---|
| `ew72` | Mesh link only, channel 149, 40 MHz | Clients |
| `ea8300` | Upper radio: mesh link only, channel 149, 40 MHz. Lower radio: clients, channel 36, 80 MHz | Clients |
| `rt3200`, `luma` | Clients only, 40 MHz, on 36, 44 or 157. **No Wi-Fi mesh: these join over their backhaul cable only.** | Clients |
| `rt3200mesh`, `lumamesh` | Mesh link + clients, channel 149, 40 MHz | Clients |

2.4 GHz is 20 MHz everywhere. When a node joins, `script/setchannels.sh` gives it a 2.4 GHz channel (1, 6 or 11) and, on `rt3200` and `luma`, a 5 GHz
client channel (36, 44 or 157) from its node number. If two neighbours end up on the same channel, run `script/setchannels.sh <5 GHz> <2.4 GHz>` on one of them
(`-` leaves a band alone; a radio that carries the mesh is never re-channelled). Flash `rt3200mesh` onto the RT3200 that should keep the mesh and `rt3200` onto the others;
flash `lumamesh` onto a Luma that has no backhaul cable (it can only join over the mesh) and `luma` onto the cabled ones. A variant takes the same release image
as its base later, and an update keeps each unit's own radio role.

The R4S is always the hub (`192.168.2.1`: gateway, firewall, DHCP). One cable from its LAN socket to a managed switch carries the LAN (VLAN 10) and the
backhaul (VLAN 20) apart from each other; a laptop cabled straight to that socket reaches it at `192.168.3.1`. The switch setup, the port map and the
wiring rules are in RUNBOOK.md section 1b. Leave the `wan` socket of every other node empty: the R4S is the only gateway and the only hub, and a node never makes itself one.
A fresh node waits at `192.168.2.19` until the hub answers and a node number (`.2` to `.17`) is free; `script/removenode.sh <N>` on the hub frees one.

One time: put your Wi-Fi secrets in a file OUTSIDE this repo (never commit it):
<pre>
printf "MESH_KEY='mesh passphrase, 8-63 characters'\nAP_KEY='initial access-point passphrase, 8-63 characters'\n" > ~/.haasmesh-secrets
chmod 600 ~/.haasmesh-secrets
</pre>
The committed `wireless_*` files only contain the placeholders `__MESH_KEY__` and `__AP_KEY__`.

Optional presets, in the same file, make a flashed node need nothing typed on it (local images only; `--publish` images carry none of this):
<pre>
ROOT_PW='root password, 8 or more characters'      # REQUIRED for local images (stored as a hash). Without it any device on the LAN is root; HAASMESH_ALLOW_NO_ROOT_PW=1 overrides
SSH_PUBKEY='ssh-ed25519 AAAA... you@laptop'          # your own PUBLIC key, authorised on every node
RECOVERY_PUBKEY='ssh-ed25519 AAAA... recovery'      # second owner key, kept offline (docs/LOCKDOWN.md)
WATCH_PUBKEY='ssh-ed25519 AAAA... watch'            # read-only key for an assistant (docs/LOCKDOWN.md)
AP_SSID='your Wi-Fi name'                            # used by a node once it has joined (otherwise HaasMeshWifi)
TIMEZONE='America/Chicago'                           # a zone name from /usr/share/zoneinfo
</pre>
The first local build also creates a mesh-management SSH key at `~/.haasmesh-meshkey` (never in the repo). Its public half is authorised on every
node and its private half goes into the R4S (hub) image only, so the monitor tab can run commands on the nodes without `setpasswds.sh`.
Keep that file and the local images private: whoever has the R4S image or the key can log in to every node.
A node never has a preset forced on it later: an existing root password or time zone is kept, and updates keep the node's own keys.

OpenWrt builds only on Linux (the package list below was dry-run tested on Ubuntu 24.04, which Lubuntu 24.04 is based on). On Windows use WSL2 Ubuntu with the repo in the Linux filesystem, not under `/mnt/c`.
`.gitattributes` keeps every script LF-ended so a Windows checkout does not break them.

Build host needs the usual OpenWrt packages plus, for the RT3200 and the R4S (they build U-Boot as part of the image), `swig`, `python3-dev`, `python3-setuptools`, `python3-pyelftools`, `bison`, `flex`, `libssl-dev`, `libgnutls28-dev`, `uuid-dev`. On Debian/Ubuntu:
<pre>
sudo apt install build-essential clang flex bison g++ gawk gcc-multilib gettext git libncurses-dev libssl-dev python3-setuptools python3-dev python3-pyelftools rsync swig unzip zlib1g-dev file wget libgnutls28-dev uuid-dev openssh-client openssl
</pre>
Build:
<pre>
git clone https://git.openwrt.org/openwrt/openwrt.git; cd openwrt
git checkout v25.12.7
# LuCI newer than the v25.12.7 pin (security fixes); setupnodebuild.sh refuses any other LuCI commit
sed 's#^\(src-git luci [^^]*\)\^.*#\1^1d5ca2b3b30b378cb4147f9c0cb4d827e5bf7473#' feeds.conf.default > feeds.conf
./scripts/feeds update -a; ./scripts/feeds install -a
git clone https://github.com/usulrasolas/haasmesh.git
export HAASMESH_VERSION=$(date -u +%Y%m%d%H%M)   # ONE value for every device of this release
haasmesh/script/setupnodebuild.sh rt3200         # or rt3200mesh | luma | lumamesh | ea8300 | ew72 | r4s
make download; make -j$(nproc)
ls bin/targets/*/*/*sysupgrade* bin/targets/*/*/*factory*   # the EA8300 first migration needs the factory image
</pre>

There are two kinds of image:
- **Local image** (the default): your real Wi-Fi keys are baked in. Use it for the first flash of a node. **Never upload it anywhere.** Anyone who gets the file can read the keys out of it.
- **Release image** (`setupnodebuild.sh --publish <device>`): the key placeholders stay unfilled, so it is safe to publish. Nodes only ever install it with their own config kept (see "Updating nodes").
  Its built-in defaults have every radio switched off, because the placeholders are publicly known. So a factory reset of a node that runs a release image leaves Wi-Fi off; re-flash a local image by wire to recover.
Two builds for the same board (`rt3200` and `rt3200mesh`, `luma` and `lumamesh`) produce files with the same name: copy the first image away before building the second.
`setupnodebuild.sh` builds the `files/` overlay (placeholders replaced by your secrets), assembles `.config` from
`etc/config/diffconfig_common` + `diffconfig_<device>`, runs `make defconfig`, and stops with an error if OpenWrt dropped any requested option.
If `make` reports the CF-EW72 image is too big, see the comment in `etc/config/diffconfig_ew72`.

NanoPi R4S: its image is `bin/targets/rockchip/armv8/*-friendlyarm_nanopi-r4s-squashfs-sysupgrade.img.gz`, written to an SD card (RUNBOOK.md section 3e), not installed
with `sysupgrade`. It needs no Wi-Fi keys (no radio), only `ROOT_PW` in the secrets file. A local R4S image holds the mesh-management private key described above: never upload it. OpenWrt's bootloader for this board only starts the 4 GB (LPDDR4) model, so
`setupnodebuild.sh r4s` copies `buildpatch/r4s/` into the tree: a bootloader patch for the 1 GB (DDR3) model. An image built that way starts **only** the 1 GB model,
and it has to be built from source (the official ImageBuilder ships the unpatched bootloader). The patch stays in the tree afterwards; it only affects R4S images.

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

A freshly flashed node (other than the R4S, which is the hub from its first boot) never serves DHCP: only the R4S does (the build writes `dhcp.lan.ignore=1` into the image only; it is not in `etc/`, so script updates never touch it).

Look (on by default). `theme/` puts one stylesheet on top of LuCI's own Bootstrap theme, plus a login banner and prompt for interactive ssh sessions; commands sent over ssh are not affected.
It adds no packages, loads nothing from the internet and changes no behaviour.

The theme files stay under 40 KB together; 8 KB of that are kept free for menu icons.

With it on, the monitor page's lamps are graded in steps:

| Lamp | Good | Fair | Poor |
|---|---|---|---|
| nodes | under 10 ms | under 50 ms | from there on |
| internet | under 50 ms | under 150 ms | from there on |
| link quality | 200 or more | 120 or more | below |
| Wi-Fi clients | under 15 | under 30 | from there on |

A lamp that changed since the last refresh flashes once and says what it was; small bars show the last 30 refreshes (kept in the open page only, gone on reload).

The light show follows the same values: light bars for link quality and clients per band, a lamp pulse that gets slower and heavier with the ping time,
a meter for the internet pings, a banner whose horizon goes out line by line as nodes drop and turns to alarm colours, and a sweep when new data lands.
The "Effects" switch on the page sets it to full, calm (nothing loops, flashes or sweeps) or off (lamps and text only); the browser remembers it.
A device set to reduced motion never gets more than calm. [docs/theme-preview/demo.html](docs/theme-preview/demo.html) plays it all with simulated data.

A node's time is that of the first of the two pings the table script always made. Link quality is batman-adv's own figure (0 to 255) for the route
from the node you are looking at, and the clients are what each node publishes every minute for the map; both columns are there with the plain look too, as text.
"No data" means a node reported nothing usable. The steps are starting points, set at the top of `theme/synth.js`.
<pre>
HAASMESH_THEME=0 haasmesh/script/setupnodebuild.sh rt3200   # build an image with the plain look instead
sh /root/script/theme.sh off                                # on a running node: plain look now, kept by script updates ("on" brings it back)
</pre>
A firmware update brings back whatever that image was built with, so build releases with the same setting. System, "Language and Style" still offers the stock themes.
[docs/theme-preview/](docs/theme-preview/) has pictures and matching colours for your own terminal program.

Updating nodes (firmware and scripts)
<pre>
# Packages: scripts use script/pkg.sh, which picks apk (OpenWrt 25.12+) or opkg (older).
# Scripts: "Update these scripts" installs the SIGNED scripts release of HAASMESH_REPO (default usulrasolas/haasmesh, release tag "scripts").
#           Make one with script/signscripts.sh <firmware.sec> in a clean checkout, then upload scripts-release/* (the script prints the commands).
#           Nodes check the signature and checksums and refuse a release that is not newer than what they run.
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
haasmesh/script/setupnodebuild.sh --publish rt3200 && make -j$(nproc) EXTRA_IMAGE_NAME=release    # repeat for luma, ea8300, ew72, r4s
haasmesh/script/signrelease.sh firmware.sec haasmesh-version.txt <the five fresh *-release-*-squashfs-sysupgrade.* files, one per board>
gh release create firmware --repo usulrasolas/haasmesh --notes "firmware" 2>/dev/null   # first time only
gh release upload firmware release/* --clobber --repo usulrasolas/haasmesh
</pre>
`EXTRA_IMAGE_NAME=release` puts `-release-` into the image file names, and `signrelease.sh` refuses any file without that mark. A local build (keys inside) additionally carries `local-keys-inside` in every image file name, set by `setupnodebuild.sh` in the build configuration, and `signrelease.sh` refuses that mark whatever else the name says. `setupnodebuild.sh` takes `--publish` only in front of the build name; anything else stops with a usage message.
`signrelease.sh` also refuses duplicate boards (stale images), unsafe file names, a version that is not 12 digits, a placeholder public key, and a secret key that does not match the committed public key.
Then use the firmware button in the monitor tab on the R4S (`script/updateall.sh`: every node downloads and checks first, then all flash, the hub last), or run `script/updatefirmware.sh` on a single node. Either way the node's config is kept.
The image for each node is chosen from its board name, so no per-device table needs editing when adding a device.
`usign`, `wget-ssl` and `ca-bundle` are already in diffconfig_common.

Tests (on the build host; uses BusyBox `ash` when installed, builds `usign` once if missing, and the map-page check needs Node with Playwright or is skipped)
<pre>
sh tests/run.sh
</pre>

Security model (what the signature does and does not protect)
- Protects: firmware images. Nodes install only images whose checksum list is signed by your offline key, never an older release, and only for their own board.
- Script updates are signed with the same key: a node installs only a scripts release made with `script/signscripts.sh`, so pushing to the repository is not enough to change what the nodes run. Still turn on 2FA, and keep `firmware.sec` off GitHub and off the build server: whoever holds it controls the nodes.
- The Wi-Fi keys that were committed before this change are still in git history: treat them as public and use new ones.
- What remains weak on purpose or for now: one Wi-Fi passphrase for everyone and no guest network; every node shares one root password; SSH accepts passwords as well as keys. The full list is in docs/DEVICE-REPORT.md section 4.
