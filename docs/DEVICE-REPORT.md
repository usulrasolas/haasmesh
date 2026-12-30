# Device report: what each image does

State of the repository on 30 Dec 2026, OpenWrt 25.12.7. Everything here is read from the configs and scripts in this repository and
from the OpenWrt source. Nothing in it has been seen on your hardware yet; section 8 lists what only hardware can confirm.

## 1. The network as a whole
| Item | Value |
|---|---|
| Subnet | `192.168.2.0/24`, one flat network for wired and Wi-Fi clients |
| Gateway, DNS, DHCP | NanoPi R4S at `192.168.2.1` |
| Node addresses | `192.168.2.2` to `.17`: a joining node takes the lowest address not yet in the hub's node list (16 nodes at most). With none free, or no list from the hub, it waits at `.19`; it never takes a client-pool address and never becomes a hub. `removenode.sh <N>` on the hub frees a number. The list survives hub firmware updates. |
| Fresh node, before joining | `192.168.2.19` |
| DHCP pool for clients | `192.168.2.20` to `.249` (230 addresses), 12 hour leases |
| Switch management | EdgeSwitch `.250`, TL-SG1024DE `.251` |
| R4S service address | `192.168.3.1/24`, untagged on its LAN socket, for a laptop cabled straight to it |
| IPv6 | Hub asks the modem for a prefix (DHCPv6) and announces a /64 from it on the LAN; ULA prefix `fd49:3716:1dd8::/48` |
| Mesh routing | batman-adv, algorithm BATMAN IV, over Wi-Fi (802.11s) and over Ethernet backhaul at the same time |

batman-adv settings, identical on every device: originator interval 1000 ms, hop penalty 10, bridge loop avoidance on, distributed ARP table on,
multicast optimisation on, fragmentation on, aggregation on, bonding off, gateway mode off (the gateway is found by DHCP, not by batman).
Backhaul MTU: 1560 on Ethernet, 2304 on the Wi-Fi mesh interface, so a full 1500-byte client packet never has to be split.

## 2. Radio plan
Each device has a radio role, so the mesh link and the 5 GHz clients share a channel only on the units flashed with a mesh variant (`rt3200mesh`, `lumamesh`): the server/mud-room RT3200, the washroom unit and the master-bedroom Luma.

| Device | 5 GHz | 2.4 GHz |
|---|---|---|
| CF-EW72 x3 | **Mesh link only**, channel 149, 40 MHz. No 5 GHz clients. | Clients, 20 MHz |
| EA8300 x2 | Upper radio: **mesh link only**, channel 149, 40 MHz. Lower radio: clients, channel 36, 80 MHz. | Clients, 20 MHz |
| The other RT3200s (`rt3200`) and cabled Lumas (`luma`) | **Clients only**, 40 MHz, channel 36, 44 or 157. No Wi-Fi mesh. | Clients, 20 MHz |
| Luma in the master bedroom, no cable (`lumamesh`) | Mesh link + clients on channel 149, 40 MHz. The mesh is its only link. | Clients, 20 MHz |
| RT3200 in the server/mud room (`rt3200mesh`) | Mesh link + clients on channel 149, 40 MHz | Clients, 20 MHz |
| RT3200 in the washroom at the core of the house, cabled (`rt3200mesh`) | Mesh link + clients on channel 149, 40 MHz. The indoor mesh radio closest to the master bedroom. | Clients, 20 MHz |
| R4S | no radio | no radio |

| Channel | Frequencies | Used for |
|---|---|---|
| 149, 40 MHz | 149+153: 5735 to 5775 MHz, centre 5755 MHz | the mesh, on every mesh radio (peers need the same primary channel and compatible widths; one width everywhere keeps it simple) |
| 157, 40 MHz | 157+161: 5775 to 5815 MHz, centre 5795 MHz | clients on one wired house node |
| 36, 40 MHz | 36+40: 5170 to 5210 MHz, centre 5190 MHz | clients on one wired house node |
| 44, 40 MHz | 44+48: 5210 to 5250 MHz, centre 5230 MHz | clients on one wired house node |
| 36, 80 MHz | 36 to 48: 5170 to 5250 MHz, centre 5210 MHz | clients on the EA8300's lower radio (barn, garage/shed) |
| 2.4 GHz, 20 MHz | channels 1, 6, 11: 2412, 2437, 2462 MHz | clients everywhere |

None of these needs radar detection (DFS). Channels 149 to 161 are U-NII-3 and 36 to 48 are U-NII-1; both are allowed in the US, and the outdoor
units use U-NII-3 only on 5 GHz. Country is set to US on every radio. Transmit power is not set: each radio runs at the lower of the regulatory limit and its own calibrated maximum.

Channel assignment: when a node joins and takes its number N (`192.168.2.N`), it sets 2.4 GHz to 1, 6 or 11 and, on `rt3200` and `luma` units, the
5 GHz client channel to 36, 44 or 157, for N mod 3 = 0, 1, 2. `script/setchannels.sh` changes it by hand. There are three clean 40 MHz client channels
for the cabled client-only house units, so with more than three some share one; put units that share on different floors or ends of the house. The same holds for the three 2.4 GHz channels.

What this costs: a wired house node whose cable fails is offline (no Wi-Fi fallback) unless it is the server/mud-room unit; the master-bedroom Luma
depends on reaching a mesh radio (the washroom unit indoors, or the barn and garage/shed CF-EW72s through its window, or the house CF-EW72), and its clients share channel 149 with the mesh, as do those of the washroom and server/mud-room units; the CF-EW72s serve
clients on 2.4 GHz only; the outbuildings reach the house through the house CF-EW72, the server/mud-room RT3200 and the washroom unit (all three cabled to the switch), so only if all are down do they lose it.
The mesh links are 40 MHz wide: the CF-EW72's Ethernet side is 100 Mbit/s, so little is lost, and the narrower channel carries further.

**Client Wi-Fi (all access points, all bands):** one name on every access point (your `AP_SSID` preset, else `HaasMeshWifi`; `HaasMeshNewNode` until a
node has joined). Security WPA2-Personal (`psk2`, AES-CCMP) with the passphrase `AP_KEY`. Fast roaming 802.11r is on (over-the-DS, keys derived
locally from the passphrase), so phones move between nodes without a full re-login. WPA3 is not enabled for clients. Clients are bridged into the
LAN: no client isolation, no guest network.

**Mesh link (`mesh0`):** 802.11s, mesh ID `HaasMesh`, security SAE (the WPA3 key exchange) with the passphrase `MESH_KEY`. 802.11s' own forwarding
is off (`mesh_fwding 0`) because batman-adv does the routing. Peers weaker than -75 dBm are refused (`mesh_rssi_threshold`).

**Wired backhaul:** no encryption and no password. Its protection is physical: VLAN 20 on the rack switch, and direct cables elsewhere.

## 3. Per device

### 3.1 NanoPi R4S (1 GB): gateway, firewall, hub. One unit, at the rack.
| | |
|---|---|
| Build name / OpenWrt target | `r4s` / `rockchip/armv8`, profile `friendlyarm_nanopi-r4s`, board name `friendlyarm,nanopi-r4s` |
| Special | Bootloader patched for the 1 GB (DDR3) model (`buildpatch/r4s/`). Must be built from source. Starts only the 1 GB model. |
| Installed by | Writing the image to a **new** SD card. Never `sysupgrade` from FriendlyWrt. Old card = the way back. |
| Radio | None |
| `eth0` (WAN socket) | To the modem. DHCP and DHCPv6 client. |
| `eth1` (LAN socket) | To EdgeSwitch port 1, MTU 1560. Carries VLAN 10 tagged (`eth1.10`, LAN, MTU 1500, bridged with the mesh in `br-lan`), VLAN 20 tagged (`eth1.20`, batman-adv backhaul, MTU 1560) and the untagged service address. |
| Addresses | `192.168.2.1/24` on `br-lan`; `192.168.3.1/24` on untagged `eth1`; WAN from the modem |
| MAC addresses | Derived from the SD card's ID by OpenWrt, written into the config on first boot so they never change (WAN, LAN socket, both VLANs and the `br-lan` bridge); backhaul uses `00:` + the last five octets of the LAN MAC. A new SD card therefore means new MAC addresses. `bat0` gets a random address on every boot, as on every node. |
| Role | Always the hub: hostname `MaxwellMesh_1`, DHCP server on, alfred master. It never searches for a parent. |
| Firewall | OpenWrt defaults. To the R4S itself from the internet: everything refused except ping, IGMP, DHCP renewals and IPv6 housekeeping (DHCPv6, MLD, ICMPv6). Through it to the LAN: IPsec (ESP and UDP 500), which OpenWrt forwards by default, over IPv4 (nothing reaches a device without a port forward, because of NAT) and over IPv6; over IPv6, ICMPv6 such as ping also reaches LAN devices once the modem delegates a prefix. LAN to internet is allowed with NAT. Extra zone `service`: a laptop on `192.168.3.x` can reach the R4S itself and nothing behind it. No port forwards. |
| LED | `red:power` is used by "flash LED"; WAN and LAN LEDs show link activity |
| Factory reset | Returns to what the installed image holds: a complete hub on a local image; on a release image a hub without root password or mesh-management key (runbook 3e) |

### 3.2 Belkin RT3200 / Linksys E8450 (UBI): three units, house. Two with `rt3200mesh` (server/mud room, washroom), one with `rt3200` (living room).
| | |
|---|---|
| Build names / target | `rt3200` and `rt3200mesh` (same packages and ports, different radio role; one release image serves both) / `mediatek/mt7622`, profile `linksys_e8450-ubi`, board name `linksys,e8450-ubi` |
| Installed by | `sysupgrade -n` from a unit already on the UBI layout. Never forced: the image refuses the old flash layout. |
| 2.4 GHz radio | Wi-Fi 4 (802.11n), 20 MHz, channel 1, 6 or 11: client access point |
| 5 GHz radio, `rt3200` | Wi-Fi 6 (802.11ax), HE40, channel 36, 44 or 157: client access point only. No Wi-Fi mesh: joins and works over its cable only. |
| 5 GHz radio, `rt3200mesh` | Wi-Fi 6, HE40, channel 149: mesh link + client access point (shares airtime with the mesh) |
| `lan1`, `lan2` | Wired clients (in `br-lan`) |
| `lan3`, `lan4` | batman-adv backhaul, MTU 1560. One of them to an EdgeSwitch backhaul port. |
| `wan` | Leave empty. The R4S is the only gateway and hub. |
| Wired speed | 1 Gbit/s |

### 3.3 Luma WRTQ-329ACN: four units, house. Three cabled (`luma`; one of them goes to the centre of the house), one in the master bedroom without a cable (`lumamesh`).
| | |
|---|---|
| Build names / target | `luma` and `lumamesh` (same packages and ports, different radio role; one release image serves both) / `ipq40xx/generic`, profile `luma_wrtq-329acn`, board name `luma,wrtq-329acn` |
| Installed by | `sysupgrade -n`; from firmware older than the switch-driver change, once with `-F -n` after the runbook's three checks |
| 2.4 GHz radio | Wi-Fi 4, 20 MHz, channel 1, 6 or 11: client access point |
| 5 GHz radio, `luma` | Wi-Fi 5 (802.11ac), VHT40, channel 36, 44 or 157: client access point only. No Wi-Fi mesh: joins and works over its cable only. |
| 5 GHz radio, `lumamesh` | Wi-Fi 5, VHT40, channel 149: mesh link + client access point. Joins and works over the mesh only. |
| `lan`, `wan` sockets | Both are batman-adv backhaul, MTU 1560. One of them to an EdgeSwitch backhaul port. No wired client port. |
| First contact | Over Wi-Fi, since it has no client port: join `HaasMeshNewNode` |
| LED ring | Driven over I2C by the scripts (spinning purple while searching, dim blue/purple when joined) |
| Power | Its own supply (not PoE) |

### 3.4 COMFAST CF-EW72 (v1), outdoor: three units. One at the house, one at the barn, one at the garage/shed.
| | |
|---|---|
| Build name / target | `ew72` / `ath79/generic`, profile `comfast_cf-ew72`, board name `comfast,cf-ew72` (the v2 is different hardware and not supported by this image) |
| Installed by | `sysupgrade -n` |
| 2.4 GHz radio | Wi-Fi 4, 20 MHz, channel 1, 6 or 11: client access point (the only band for clients on this unit) |
| 5 GHz radio | Wi-Fi 5, VHT40, channel 149: mesh link only |
| `eth0` (PoE socket) | batman-adv backhaul, MTU 1560. House: EdgeSwitch port 13, powered by the switch (802.3af/at). Barn, garage/shed: through its own PoE supply to the EA8300's backhaul socket. |
| `eth1` | Wired client port (in `br-lan`) |
| Wired speed | **100 Mbit/s** (both sockets are 10/100) |
| Flash | 16 MB, the tightest of the fleet |

### 3.5 Linksys EA8300: two units. One at the barn, one at the garage/shed.
| | |
|---|---|
| Build name / target | `ea8300` / `ipq40xx/generic`, profile `linksys_ea8300`, board name `linksys,ea8300` |
| Installed by | The hardest of the fleet: from 19.07/21.02 first to stock OpenWrt 22.03.7, then `fw_setenv kernsize 500000` and the **factory** image with `sysupgrade -n -F` (runbook 3b). Do it on the bench, one unit at a time. |
| 2.4 GHz radio | Wi-Fi 4, 20 MHz, channel 1, 6 or 11: client access point |
| 5 GHz radio, upper band (limited by hardware to 5490 to 5835 MHz) | Wi-Fi 5, VHT40, channel 149: mesh link only. A second path to the house besides the cable to its CF-EW72; indoors, so weaker than the outdoor unit. |
| Second 5 GHz radio, lower band (limited by hardware to 5170 to 5330 MHz) | Wi-Fi 5, VHT80, channel 36, fixed: client access point. Its clients do not share airtime with the mesh. |
| `lan1`, `lan2` | batman-adv backhaul, MTU 1560: one of them to the CF-EW72 at that site. Which physical sockets these are is not confirmed. |
| `lan3`, `lan4` | Wired clients |
| `wan` | Leave empty |
| CPU | The start-up script pins the CPU frequency at 716 MHz (carried over from the original project) |

## 4. Security settings, all devices
| Area | Setting |
|---|---|
| Client Wi-Fi | WPA2-Personal (AES), 802.11r fast roaming, one passphrase (`AP_KEY`) for the whole mesh |
| Mesh Wi-Fi | 802.11s with SAE, separate passphrase (`MESH_KEY`), on the CF-EW72s, the EA8300s and the `rt3200mesh` and `lumamesh` units only |
| Wired backhaul | Not encrypted, not authenticated. Kept apart from the LAN by VLAN 20 on the switch, but anything plugged into a backhaul switch port or a node's backhaul socket is inside the mesh: spare backhaul ports 14-16 are switched off, and the rack and the outdoor units' cables need to be physically out of reach of strangers. |
| Wi-Fi keys in images | In local images only. Release (`--publish`) images hold placeholders and ship with every radio switched off. |
| Root login | SSH (dropbear, port 22), password and key login both allowed. Password: your `ROOT_PW` preset (stored as a SHA-512 hash; the build refuses a local image without it unless overridden). The same password on every node. Keys: your `SSH_PUBKEY` preset and the mesh-management key (local images; kept across updates, gone after a factory reset on a release image). |
| Hub to nodes | The R4S holds the mesh-management private key and can run commands as root on every node (this is how the monitor tab works). The hub learns each node's host key the first time it connects and refuses the node if the key later changes (`StrictHostKeyChecking accept-new`), so a device that merely takes over a node's address is not sent passwords or Wi-Fi keys. `removenode.sh <N>` forgets a key after a re-flash. The first connection to a new node is still taken on trust. |
| Web interface | LuCI on the LAN only, over HTTPS (port 443, a self-signed certificate per node, so the browser warns once) and still over HTTP (port 80, which joining nodes use to fetch the node list; a password typed there is readable by anyone with the Wi-Fi key). Session time-out is raised to 100 hours on the hub and on joined nodes (from the original project). The page that runs commands answers only a POST carrying the session's token. |
| Open on the LAN without a login | the static pages on port 80 (node list `/allnodes.txt`, mesh map), `/cgi-bin/newhaasnode` (adds a node address `.2` to `.17` to the hub's list and nothing else; used by joining nodes), `iperf3` server on port 5201 on every node, alfred (mesh information exchange, no password). **Any device on the LAN or Wi-Fi can write to alfred and call the join page.** The scripts therefore accept nothing from them but well-formed node addresses and MAC addresses, and escape what goes into the map page; what such a device can still do is make the monitor tab and the map show false entries, occupy all 16 node numbers so that a new node cannot join until you remove them, add a false node entry that blocks a Wi-Fi or mesh change until you repeat it with `force`, or blank the map with malformed data. |
| From the internet | Only the R4S faces it; see its firewall row in 3.1. No port forwards, no remote management. |
| Firmware updates | From the hub, all nodes download and check first and flash only if every one succeeded, the hub last. Signed: nodes verify a usign (Ed25519) signature over the checksum list, then the image checksum, then dry-run it, never install an equal or older release, and only take the image for their own board. **The signing key in the repository is still the placeholder: commit your real public key before building, or nodes cannot update themselves.** |
| Script updates | Signed with the firmware key: a node installs only a scripts release made with `script/signscripts.sh` (signature over the checksum list, then checksums, never an equal or older release, never older than its firmware). A push to GitHub alone changes nothing on the nodes. |
| Installed but not configured | OpenVPN, banIP (both off until you set them up) |
| Known weaknesses that remain | One Wi-Fi passphrase for everyone, no guest network, and management frame protection off: a guest's phone is on the same network as the nodes' login pages. SSH accepts passwords as well as keys (kept on purpose: with keys only, a lost key means a reset on every unit). Every node has the same root password, and the mesh-management key cannot be replaced by an update, only by re-flashing local images. The old Wi-Fi passphrase is in this repository's public history: never reuse it. |
| Removed | `luci-app-commands` (unused; had a cross-site flaw fixed after 25.12.7) |
| Web interface version | LuCI pinned to commit `1d5ca2b3` (security fixes newer than 25.12.7) |

## 5. Rack switches
| Switch | Role | Settings |
|---|---|---|
| Ubiquiti EdgeSwitch 48 750W | Core | Port 1 trunk to the R4S, port 2 trunk to the TL-SG1024DE (VLAN 10 + 20 tagged, tagged frames only); ports 3 to 16 backhaul (VLAN 20 untagged), port 13 with PoE 802.3af/at; ports 17 to 48 LAN (VLAN 10 untagged); SFP ports unused. Frame size 9216 on trunk and backhaul ports. Ingress filtering on everywhere. PoE off on every port but 13. Management `192.168.2.250` on VLAN 10. Commands: `switch/edgeswitch-48.cli`, then `switch/edgeswitch-48-management.cli`, serial console only. |
| TP-Link TL-SG1024DE | Optional expansion | Port 1 trunk, 2 to 8 backhaul, 9 to 24 LAN, management `.251`. No PoE. |
| TP-Link TL-SG1016 | LAN only | Unmanaged; on a LAN port |

## 6. What is built in, and what you still do by hand
| Built into a local image | Still by hand |
|---|---|
| Wi-Fi keys, mesh name | The first flash of each unit (runbook section 3) |
| Root password, your SSH key, Wi-Fi name, time zone (optional presets) | The EA8300's two-stage migration and socket check |
| Mesh-management key (hub commands every node) | Writing the R4S SD card |
| Node address, hostname, joining the hub, Wi-Fi channels | Pasting the two switch command files on the serial console |
| R4S: hub role, DHCP range, firewall zone, fixed MAC addresses | Committing your firmware signing key (once) |

## 7. Images
Test builds made on 30 Dec 2026 with dummy keys and every preset set, from the files as merged. Sizes in MiB (1 MiB = 1,048,576 bytes). The images you flash are the ones you build on your own machine with your secrets file.

| Device | Image | Size | Flash limit | Built with |
|---|---|---|---|---|
| CF-EW72 | `...-ath79-generic-comfast_cf-ew72-squashfs-sysupgrade.bin` | 11.6 MiB | 15.8 MiB (16192 KiB) | official ImageBuilder 25.12.7 + this repository's files |
| RT3200 | `...-mediatek-mt7622-linksys_e8450-ubi-squashfs-sysupgrade.itb` | 15.6 MiB | 128 MB NAND | same |
| RT3200, `rt3200mesh` build | same file name as above | 15.6 MiB | 128 MB NAND | same |
| Luma | `...-ipq40xx-generic-luma_wrtq-329acn-squashfs-sysupgrade.bin` | 14.5 MiB | 128 MB NAND | same |
| Luma, `lumamesh` build | same file name as above | 14.5 MiB | 128 MB NAND | same |
| EA8300 | `...-linksys_ea8300-squashfs-sysupgrade.bin` and `...-squashfs-factory.bin` (first migration) | 12.4 MiB / 15.3 MiB | 256 MB NAND | same |
| R4S | `...-rockchip-armv8-friendlyarm_nanopi-r4s-squashfs-sysupgrade.img.gz` | 14.5 MiB | SD card | full source build with the patched bootloader |

The ImageBuilder images use OpenWrt's released packages, so they show that the package set and the files fit; your own source builds are what you flash.

## 8. What was verified here, and what only hardware can show
| Verified without hardware | How |
|---|---|
| Every requested package survives `make defconfig`, all seven build names, local and release builds (`--publish` of the two mesh variants is refused by design) | real v25.12.7 tree with feeds at the pins |
| Radio roles: each build's wireless file read by the real `uci` shows the planned radios, channels, widths and mesh interfaces; `setchannels.sh` run against them with the real `uci` moves only the channels it should, and never a radio that carries the mesh | emulated run; unit tests |
| Images build and fit | table above |
| R4S network config is valid for OpenWrt's network manager; MTU and MAC handling; first-boot script | read against the netifd and OpenWrt sources by an independent reviewer; unit tests |
| Bootloader patch applies to U-Boot 2025.10 and matches the DDR3 sibling boards | reviewer; source build |
| The R4S bootloader really is built for DDR3 | built tree: `# CONFIG_RAM_ROCKCHIP_LPDDR4 is not set`, memory setup `rk3399-sdram-ddr3-1866` |
| R4S image contents: no wireless config, both first-boot scripts, key files mode 600, no plain password, LuCI at the pinned commit, LED `red:power` | built root filesystem and device tree inspected |
| R4S first-boot scripts with the image's own `uci` and `jsonfilter` (run under emulation): MACs, MTUs, hub DHCP range, hostname, firewall zone, root password hash and time zone all set; a second run changes nothing | emulated run against the built image |
| The network files of all five devices and the wireless files of the six radio builds parse with the real `uci` | same |
| Port names, radio paths and band limits of all devices | OpenWrt device trees |
| Every device's Ethernet driver accepts MTU 1560 | kernel and OpenWrt driver sources |
| Signed updates: each board takes only its own image; a release signed with another key, an image or checksum list changed after signing, an equal or older version and the placeholder key are all refused; the flash keeps the node's settings | end-to-end test with real `usign`; each check was also removed in a copy to confirm the test then fails |
| Data any LAN device can write (alfred, DHCP host names, the join page) cannot become a command, an ssh option or script in a page | unit tests; the map page is built by the real script from hostile data and loaded in a headless browser |
| Wi-Fi and mesh changes go to every node or none; a joining node never becomes a hub or takes a client address | unit tests with a stub `ssh` |
| Build guards: root password required, misplaced `--publish` refused, local images marked in their file names and refused by the signing script, build-host umask not carried into the image | unit tests; file names checked on real builds |
| Presets: no plain password in an image, nothing in release images, private key never replaced | unit tests |
| Scripts behave on a node without a radio | unit tests |
| Map page works with jQuery 3.8.0 | headless browser test |

| Not verifiable until hardware | Risk if wrong | Where it is checked |
|---|---|---|
| **The 1 GB R4S boots the patched bootloader** | R4S does not start; put the old card back | runbook 3e |
| R4S MAC addresses stay the same across reboots | new addresses after a reboot; modem lease churn | runbook 3e, step 6 |
| **EA8300 two-stage migration** (never run on a real unit) | unit boots its other firmware slot or needs recovery | runbook 3b, on the bench |
| EA8300: which sockets are `lan1`/`lan2` | CF-EW72 plugged into a client socket: no mesh link | runbook 3b |
| EdgeSwitch accepts the commands as written on its firmware | a command is refused; nothing is harmed on the serial console | runbook 1b |
| TL-SG1024DE / TL-SG1016 pass 1582-byte frames | pages hang through that switch | runbook 4, large ping |
| CF-EW72 accepts 802.3af/at from the switch | it does not power up; keep its injector | runbook 1b |
| RT3200 units are on the UBI layout with a new enough bootloader | `sysupgrade` refuses; run the UBI installer first | runbook 3a |
| Luma first upgrade, LED ring | see runbook 3c | runbook 3c |
| **Mesh at 40 MHz with SAE between the RT3200 (MediaTek, HE40) and the CF-EW72 / EA8300 (Qualcomm `ath10k-ct`, VHT40), and a mesh-only radio on `ath10k-ct`** (the settings are valid per the OpenWrt and kernel sources; no hardware has shown it) | no mesh link, so the outbuildings have no path | runbook 2, step 6 |
| The master-bedroom Luma is in range of a mesh radio in the house | that Luma cannot join | runbook 3c |
| Wi-Fi link quality from the house to the barn and the garage/shed | slow or no link to that building | after cutover |
| Throughput of the R4S above MTU 1500 (two offload features are off) | lower peak speed | runbook 4, `iperf3` |

## 9. The old mesh as found (30 December 2026)
The unit-by-unit table is in `docs/handoff/README.md`. What it means for this design:

| Finding | Consequence |
|---|---|
| RT3200s on snapshot r17341 (2021): `.1` mud/server room (old hub), `.2` living room, `.3` washroom | All three need the bootloader installer step before the new image. `.2` has no mesh role and is the one to try first. |
| Lumas on snapshot r14933 (2020), no compat version; `.12` bedroom on radio, `.14` and `.15` cabled, #11 unpowered | Expect the forced flash path of runbook 3c. They take their own root password, not the hub's key. |
| EA8300s at `.5` (garage/shed) and `.6` (barn), both on 19.07, both in service | Two-stage migration for both; no spare unit to rehearse on. |
| Only one CF-EW72 (`.8`, garage/shed roof) on the mesh; the house roof one and the barn one absent, probably unpowered | The outbuildings reach the house today through the RT3200s' radios at 220-255 of 255, so the house roof unit is an improvement, not a prerequisite. PoE type still unread. |
| The old mesh already runs on 5 GHz channel 149 | The channel plan changes nothing for the outbuilding links. |
| R4S WAN holds a public address straight from the modem | No address clash; the R4S is the only firewall; expect a new public address after the card swap. |
