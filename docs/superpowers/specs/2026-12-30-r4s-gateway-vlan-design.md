# NanoPi R4S gateway, LAN/backhaul VLANs, and pre-deploy dependency bumps

Status: approved, built and merged. This is the design record as approved; where later work changed a detail (a second mesh variant `lumamesh`, the washroom mesh unit, the security hardening after the audits), RUNBOOK.md and docs/DEVICE-REPORT.md are the current reference.
Tags: **[owner]** = decided or stated by the owner. **[call]** = design choice, open to correction.
**[verify]** = not provable without the hardware; has a check in "Acceptance checks".

## Intent
- The NanoPi R4S is the gateway and firewall for the mesh **[owner]**. WAN is plain DHCP from the modem **[owner]**.
- The switches are all in one rack at the house **[owner]**. One CF-EW72 connects there; the other two are in the barn and the
  garage/shed, each connected to a more powerful router there **[owner]**: the two EA8300s (matched from the runbook's fleet list).
- Treat the switches as building blocks, with LAN and backhaul isolated from each other **[owner]**.
- Move devices that accept PoE onto the PoE switch **[owner]**.
- Bring dependencies up to date before the first deployment **[owner]**.

Non-goals: guest/IoT networks, VPN, ad blocking, WAN failover, configuring the switches from this repo.
Failure even if it "works": two hubs on one mesh; client traffic on the backhaul VLAN; a silent large-packet drop;
damage from passive PoE; no way back to the current setup.

## Approaches considered
| | Approach | Trade-off | Result |
|---|---|---|---|
| A | R4S is a batman-adv member and hub, single untagged backhaul port | Clients cannot use the switches | Superseded by A+VLAN |
| **A+VLAN** | As A, with LAN and backhaul as tagged VLANs on the R4S port | Needs a managed switch next to the R4S (owned) | **Chosen**, from the owner's request for isolation |
| B | R4S on plain LAN, feeding one RT3200 | All traffic depends on that RT3200; monitoring needs rework | Rejected |
| C | R4S upstream only, RT3200 stays hub | Double NAT, two firewalls | Rejected |

## Topology
```
modem -- eth0 [R4S] eth1 ==trunk== [EdgeSwitch 48 750W] ==trunk== [TL-SG1024DE]
                                     |  LAN ports (VLAN 10) -- PCs, TL-SG1016
                                     |  backhaul ports (VLAN 20) -- RT3200, Luma
                                     |  backhaul + PoE (VLAN 20) -- CF-EW72 (house)
                                                                      ~ Wi-Fi mesh ~
                      barn:         CF-EW72 eth0 -- backhaul port [EA8300] client ports -- wired clients
                      garage/shed:  CF-EW72 eth0 -- backhaul port [EA8300] client ports -- wired clients
```
The barn and garage/shed reach the house over the Wi-Fi mesh only **[owner]**. They need no VLANs and no
different images: the EA8300's normal backhaul port (`lan1`/`lan2`, socket mapping still **[verify]**) connects straight to the CF-EW72's `eth0`,
with that site's existing power for the CF-EW72.
Later, not in this work: a garage-to-shed link through the existing oversized conduit **[owner]**. It would join backhaul ports at each end
(the EA8300 has a second one), so the design does not change. Prefer fiber between buildings.
| VLAN | Purpose | On the R4S |
|---|---|---|
| 10 | LAN: wired clients, switch management | `eth1.10`, port of `br-lan` |
| 20 | Backhaul: batman-adv only | `eth1.20`, `bat_eth1` |
| untagged | Service access to the R4S; not carried by a configured switch | `eth1`, `192.168.3.1/24` |

One gigabit link carries both VLANs. WAN is also gigabit and the link is full duplex, so internet traffic is not
limited by sharing it. LAN-to-Wi-Fi traffic enters and leaves the R4S once each, so it shares that same 1 Gbit/s per direction.

### Addresses in 192.168.2.0/24
`.1` R4S; `.2-.17` nodes; `.19` freshly flashed node; `.20-.249` DHCP (start 20, limit 230); `.250` EdgeSwitch; `.251` TL-SG1024DE.

### Frame sizes
- Backhaul payload (MTU) 1560. Ethernet frame = 1560 + 14 header + 4 checksum = **1578**; with a VLAN tag **1582**.
- EdgeSwitch: per-port `mtu`, default 1518, range 1518-9216 (CLI Command Reference, "mtu"). **Must be raised; the default drops our large frames.** Use 9216.
- TL-SG1024DE lists 9-10 KB and TL-SG1016 lists 10 KB; the owner's hardware versions are not known **[verify]**.
- Fallback if a switch fails the test: backhaul MTU 1500 on every node; batman-adv then fragments.

## R4S image (new device name `r4s`)
Target `rockchip/armv8`, profile `friendlyarm_nanopi-r4s` (standard edition; the unit reports a locally administered MAC,
while the Enterprise edition reads its MAC from an EEPROM).

1. **Network.** `eth0` = WAN (DHCP and DHCPv6). `eth1` MTU 1560. `eth1.10` MTU 1500, bridged with `bat0` in `br-lan`.
   `eth1.20` MTU 1560 as `bat_eth1`. The batman-adv options match the other nodes.
   MTU and MAC go in explicit `config device` sections for `eth1`, `eth1.10` and `eth1.20`: netifd ignores them on an interface
   whose device has its own section, and it silently ignores an MTU the driver refuses.
2. **Always the hub.** Ships as `192.168.2.1` with DHCP on, using the values `lookforparent.sh` sets on a hub.
   `monstart.sh` only starts the parent search on `.19`, so the R4S never runs it. The build must not add `dhcp.lan.ignore` for this device.
3. **Stable MACs.** OpenWrt derives this board's MACs from the SD card ID into `/etc/board.json`, but only writes them to
   the network config when no config was shipped. Ours is shipped, so a first-boot script copies them over and gives
   `bat_eth1` the `00:` + last five octets address that `fixbatethmac.sh` uses. Without this, addresses may change between boots **[verify]**.
4. **Firewall.** OpenWrt defaults (WAN input rejected, NAT on) plus a `service` zone: may reach the R4S, may not forward anywhere.
5. **No radio.** No `wireless` file. `setupnodebuild.sh` gets an explicit list of radio-less devices, for which it needs no
   secrets file and skips the placeholder and radio-off steps. A device not on that list still fails if its `wireless_` file is missing.
   `getapssid.sh` and `getmeshname.sh` say there is no radio instead of printing an error in the monitor tab.
6. **Device-only files** (MAC and firewall first-boot script) live outside `etc/`, because `setupnode.sh` copies `etc/`
   onto every live node.
7. **LED and updates.** `flashled.sh` learns this model. Its board name already fits `signrelease.sh` and `updatefirmware.sh`; tests cover it.

### Install and rollback
FriendlyWrt reports `friendlyelec,nanopi-r4s`; the image accepts `friendlyarm,nanopi-r4s`. Do not use `sysupgrade` and do not force it.
Write the image to a **new** SD card. Keep the FriendlyWrt card untouched: putting it back is the rollback for the R4S.
The WAN MAC will change, so the modem may need a power cycle before it gives out an address.

## Switches (documented in the runbook, applied by hand)
All ports have PVID, membership and ingress filtering set explicitly. **Ingress filtering is off by default on the EdgeSwitch**, and with it off a port
accepts tagged frames for VLANs it does not belong to, so VLAN membership alone would not isolate the two networks.

| EdgeSwitch ports **[call]** | Type | PoE |
|---|---|---|
| 0/1 | Trunk to R4S (10, 20 tagged; tagged frames only) | off |
| 0/2 | Trunk to TL-SG1024DE (same) | off |
| 0/3-0/12 | Backhaul (20 untagged) | off |
| 0/13 | Backhaul for the house CF-EW72 (20 untagged) | auto (802.3af/at) |
| 0/14-0/16 | Spare backhaul (20 untagged) | off until needed |
| 0/17-0/48 | LAN (10 untagged) | off |

- The CLI modes are `poe opmode auto`, `passive24V`, `shutdown`. No port may be left in `passive24V`: the switch is second-hand, so check
  every port before connecting anything. Factory default is PoE+ auto-detect.
- First access: factory reset, then DHCP or fallback `192.168.1.2`, login `ubnt`/`ubnt`; change it at once. Update the firmware before configuring.
- Set management VLAN 10 and address `.250` **last**, from the serial console or a port already in VLAN 10, or you lock yourself out. Then `write memory`.
- TL-SG1024DE **[call]**: port 1 trunk, 2-8 backhaul, 9-24 LAN, management `.251`. Its web page may answer on every VLAN **[verify]**;
  set a strong password. It is optional: the EdgeSwitch alone has enough ports today.
- TL-SG1016: unmanaged, on a LAN port, isolation mode off if it has that switch.
- PoE: CF-EW72 only (listed 802.3af/at, 48 V x 0.32 A = 15.4 W), and only the house unit. Check its label first **[verify]**.
  The barn and garage/shed units keep the power they have now.
  The RT3200, EA8300, Luma and R4S keep their own supplies.

### Every unit and its ports (deep-dive check against the 25.12.7 source)
| Unit | Count, place | Backhaul | Clients | WAN | Wired speed | Notes |
|---|---|---|---|---|---|---|
| R4S | 1, rack | `eth1.20` (trunk, EdgeSwitch 0/1) | `eth1.10` feeds the LAN ports | `eth0` to modem | 1 Gbit/s | no radio; fixed hub |
| RT3200 | 3, house | `lan3` or `lan4` to a backhaul port | `lan1`, `lan2` | `wan` empty | 1 Gbit/s | one of them is today's `.1`; becomes a plain node |
| Luma | 1+, house | `lan` or `wan` to a backhaul port | none (Wi-Fi only) | none | 1 Gbit/s | needs its own power |
| CF-EW72 | 1, house | `eth0` to EdgeSwitch 0/13 (PoE) | `eth1` | none | **100 Mbit/s** (both ports are 10/100) | |
| EA8300 | 1 barn, 1 garage/shed | `lan1` or `lan2` to the CF-EW72 | `lan3`, `lan4` | `wan` empty | 1 Gbit/s | reaches the house over Wi-Fi; socket mapping **[verify]** |
| CF-EW72 | 1 barn, 1 garage/shed | `eth0` (existing PoE supply) to the EA8300 | `eth1` | none | 100 Mbit/s | |

Limits found in this check:
- **R4S memory: the unit is the 1 GB model [owner, confirmed by `free` and the status page].** The 25.12.7 bootloader for this board is built
  for LPDDR4 memory only (`CONFIG_RAM_ROCKCHIP_LPDDR4`), which the 4 GB model has; the 1 GB model has DDR3 and does not boot it.
  Chosen route **[owner]**: stay on OpenWrt 25.12.7 and carry a small bootloader patch (`buildpatch/r4s/`) that switches the R4S to the
  DDR3-1866 setup its sibling boards use. `setupnodebuild.sh r4s` copies the patch into the tree, so the R4S image **must be built from source**
  and then boots only the 1 GB model. Boot is **[verify]** on the unit; a card that does not boot harms nothing.
  Fallback if it does not boot: a full FriendlyWrt 25.12 build (vendor bootloader and kernel), as a separate piece of work.
- **One backhaul cable per node into the rack.** `fixbatethmac.sh` gives both backhaul ports of a node the same MAC, so two cables from one node
  into the same VLAN would confuse the switch. The second port is for a direct link to another node, as in the barn.
- **R4S LAN chip above MTU 1500.** The `r8169` driver switches off checksum and segmentation offload on `eth1`. Expected to be invisible on this CPU; the bench measures it.
- **Node addresses.** The hub hands out `.2-.17`, so at most 16 nodes besides the R4S.
- **Scripts that assume a radio.** `setapssidpw.sh`, `setmeshssidpw.sh` and the factory-reset button run on every node including the hub. On the R4S the
  wireless steps are skipped without errors, and a factory reset returns it to a working hub (its image holds no Wi-Fi keys). `flashled.sh` uses `red:power`.

### Wiring rules
1. A node's backhaul port goes to a backhaul port. A node's *client* port never goes to a LAN port (second path between the same networks).
2. Once the R4S is the hub, every other node's WAN socket stays empty: a fresh node that finds no hub but has a WAN address makes itself the hub.
   In the barn and garage/shed, the CF-EW72 cable goes in the router's backhaul port, never its WAN socket.
3. At least one radio node stays wired, since the R4S has no radio.
4. One backhaul cable per node into the rack switch (see above).

## Presets: as little typing per node as possible **[owner: all six]**
Optional values in the secrets file, plus one generated key, are built into LOCAL images only. `--publish` images carry none of them.

| Preset | In the image | Applied |
|---|---|---|
| `ROOT_PW` | SHA-512 hash, file mode 600 | first boot, only if root has no password |
| `SSH_PUBKEY` | `/etc/dropbear/authorized_keys` | from the image |
| mesh-management key (generated once, `~/.haasmesh-meshkey`) | public half on every node; private half in the hub (R4S) image only | from the image; replaces the `setpasswds.sh` step |
| `AP_SSID` | `/etc/haasmesh/ap_ssid` | when a node joins (`lookforparent.sh` via `apssid.sh`) |
| `TIMEZONE` | zone name and rule | first boot, only if still on the default |
| Switch commands | `switch/edgeswitch-48.cli` in the repo | pasted by hand |

Rules: a preset never overrides a choice already made on a node; updates keep the node's own password and keys; the plain password is never stored.
Cost: local images and the key file can log in to every node, so they stay private (they already hold the Wi-Fi keys).

## Dependency changes
| Item | Change | Reason |
|---|---|---|
| OpenWrt | stay on v25.12.7 | newest stable |
| LuCI feed | pin to `1d5ca2b3b30b378cb4147f9c0cb4d827e5bf7473` (openwrt-25.12, 2026-12-29) | security fixes after 25.12.7 in luci-base and luci-app-openvpn |
| `luci-app-commands` | remove | unused here; had cross-site command execution fixed after 25.12.7 |
| jQuery | 3.5.1 to 3.8.0; ship only `jquery.min.js` and its licence, same path | one file is used; the folder is 1.8 MB |
| Springy | keep 2.7.1 | locally patched; 2.8.0 only adds small features |

## Cutover
1. Configure and test the switches on the bench.
2. Boot the R4S from the new card, with WAN connected, and bench-test it with one node of each type. This replaces the
   runbook's "RT3200 becomes the hub" step. Keep the bench off the live switch.
3. Flash the remaining nodes in the runbook's order, then move the rack to the new switch layout and the R4S to the new card.
4. The barn and garage/shed lose their link when either end moves to the new mesh key. Treat each site as one job, once the house
   CF-EW72 is on the new mesh. Bring the EA8300 to the bench: it needs the runbook's two-stage migration (section 3b) and its port
   mapping confirmed, which should not be done for the first time in the barn. Then, at the site, flash the CF-EW72
   **before** cabling it to the EA8300. Wired batman-adv has no key, so a new-mesh node cabled to an old-mesh node joins the two meshes,
   with both hubs and overlapping addresses. For the same reason, no old-firmware node ever goes on a VLAN 20 port. Expect that site to be offline until its pair is done.
5. If another device holds `192.168.2.1` today, it is reflashed as an ordinary node before the R4S goes live.

Rollback covers the gateway and switches. Reflashed nodes cannot rejoin the old mesh, so the old gateway card alone does not restore Wi-Fi.

## Acceptance checks
Before hardware:
- `setupnodebuild.sh` works for all five devices in both modes; every requested option survives `make defconfig`; a missing `wireless_` file still fails for radio devices.
- All five images build and fit; interface, LED and SD-card names match the shipped device tree and board files.
- `signrelease.sh` and `updatefirmware.sh` select the R4S image and no other; the node map still renders with jQuery 3.8.0.

On the bench:
- MACs on `eth0`, `eth1` and `bat_eth1` are the same after two reboots; `myip.sh` prints `192.168.2.1`.
- MTU took effect: `ip link` shows 1560 on every backhaul port of every device type.
- Large frames: give two backhaul interfaces temporary addresses, then `ping -s 1532` (1532 + 28 = 1560) passes across every switch in the path.
- Isolation: a laptop on a backhaul port gets no DHCP; `tcpdump ether proto 0x4305` on a LAN port shows nothing; tagged VLAN 20 frames sent into a LAN port do not arrive.
- A fresh node on a backhaul port gets an address in `.2-.17` and uses `192.168.2.1` as gateway; pulling its cable moves it to the Wi-Fi mesh.
- At the barn and garage/shed: `batctl o` on the site's router lists the R4S, and a wired client there reaches the internet.
- `iperf3` through the R4S (LAN port to a wired node, and LAN to WAN) reaches the speeds expected of gigabit links.
- From the WAN side, no R4S service answers (ping is allowed by OpenWrt's default firewall). With a laptop directly on `eth1`, `192.168.3.1` answers.

## Left to the builder
File layout for device-only files, exact runbook wording, and test tooling, within the rules above.
