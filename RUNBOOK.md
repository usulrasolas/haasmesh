# Reflash runbook: whole mesh to OpenWrt 25.12.7

Your fleet: NanoPi R4S (1 GB model; gateway, firewall and hub at the rack), 3x Belkin RT3200 (house: server/mud room, washroom, one more), 4 Lumas (house: three cabled, one in the master bedroom with no cable), 3x CF-EW72 outdoor
(one at the house and one at the garage/shed, both on roofs; one at the barn), 2x Linksys EA8300 (one each at the barn and the garage/shed, cabled to the CF-EW72 there).
Rack switches: Ubiquiti EdgeSwitch 48 750W (core), TP-Link TL-SG1024DE (optional expansion), TL-SG1016 (unmanaged, LAN only).
The barn and the garage/shed reach the house over the Wi-Fi mesh only.

**Units that carry the Wi-Fi mesh in the house** (each must get a mesh image and stay cabled to the switch, except the bedroom Luma):

| Unit | Image | Why |
|---|---|---|
| House CF-EW72 (outdoor) | `ew72` | sees the barn and garage/shed CF-EW72s; all outdoor units see each other |
| Server/mud-room RT3200 (old `.1`, the old hub) | `rt3200mesh` | second landing point for the outbuildings |
| Washroom RT3200 (core of the house, old `.3`) | `rt3200mesh` | the indoor mesh radio closest to the master bedroom |
| Master-bedroom Luma (no cable, by the window) | `lumamesh` | its only link; it also sees the barn CF-EW72 and mostly the garage/shed one through the glass |

Every other house unit gets the plain `rt3200` or `luma` image: cable only, both radios for clients. Those are the living-room RT3200 (old `.2`)
and the three cabled Lumas (old `.14`, `.15`, and #11 for the centre of the house).
A mesh variant can be flashed on as many units as you like; the cost is that its 5 GHz radio shares channel 149 with the mesh.

After the migration the R4S is the only hub (`192.168.2.1`). Any RT3200 that was the hub before becomes an ordinary node.

Items marked **[unverified]** are things I could not test from here. Stop and check them on the first unit.

## 0. Rules that prevent most disasters
1. **One fresh node at a time.** Every freshly flashed node comes up as `192.168.2.19` (the "dummy node" address). Two at once will collide.
2. **Never flash a unit you have not identified.** Run `cat /tmp/sysinfo/board_name` first. Expected values: `linksys,e8450-ubi`, `linksys,ea8300`, `luma,wrtq-329acn`, `comfast,cf-ew72`
   (and on the R4S `friendlyelec,nanopi-r4s` while it still runs FriendlyWrt, `friendlyarm,nanopi-r4s` on the new image).
3. **Always dry-run first, with the same options you will flash with:** `sysupgrade -T -n <image>`. Silence means the image is accepted.
   Anything else: read the message and follow the device's section below. `-F` switches the safety checks off, so it is allowed only in the two
   migrations described in 3b (EA8300 step B, factory image after the `kernsize` change) and 3c (Luma, after its checks). **Never** use `-F` on an RT3200.
4. **Use `-n`** (no config kept). Your old nodes are on 19.07 or old snapshots, so settings cannot carry over, and the new network config replaces them anyway.
5. **Keep the old image / a config backup** for each device type in case you need to go back: on each old node run `sysupgrade -b /tmp/old.tar.gz` and copy it off.
6. **Never upload a local image.** The images you flash by hand contain your Wi-Fi keys. Only `--publish` builds are safe to put on GitHub.
7. A reset of 5+ seconds on a running node erases its settings and password (your firmware's `rc.button/reset`), and so does
   "Reset node(s) to factory state" in the monitor tab. On a node that has since self-updated to a release image, the reset also leaves
   **Wi-Fi off** (release images hold no real keys), no root password and none of your SSH keys: reach it by wire and re-flash a local image with
   `sysupgrade -n`. It is at `192.168.2.19` on a client port with no backhaul cable; with a backhaul cable it rejoins the hub and takes a free `.2`-`.17` address.
   A **Luma** has no client port and, in that state, no Wi-Fi: carry it to the rack, cable it to a free backhaul port, wait for it to join, and reach it
   from a LAN port at the address the monitor tab shows (no password is set, so `ssh root@192.168.2.N` logs straight in **[unverified]**).
   The R4S is a special case: see the end of section 3e. So is the server/mud-room RT3200: after a reset it must be re-flashed with the
   `rt3200mesh` local image specifically, or it comes back without its mesh radio role. The same holds for the master-bedroom Luma and `lumamesh`;
   without its mesh role that Luma cannot join at all. The washroom unit needs its mesh variant again as well.

8. **Never cable an old-firmware node to a new one, or to a backhaul switch port.** Wired mesh links have no password: the cable would join the
   old and the new mesh, with two hubs and overlapping addresses. Flash first, cable second.
9. **One backhaul cable per node into the rack switch.** Both backhaul ports of a node carry the same MAC address; two cables from one node into
   the switch confuse it. The second backhaul port is for a direct link to another node (EA8300 to CF-EW72 in the barn).
10. **Leave every node's `wan` socket empty.** The R4S is the only gateway and the only hub; a node never makes itself one.
11. **A node's client port never goes into a LAN port of the switch** (that makes a second path between the same networks). Wired clients plug
    into the switch's LAN ports or into a node's client ports.

12. **Keep the house CF-EW72, the server/mud-room RT3200 and the washroom unit cabled to the switch.** They are the bridges between the wired side
    and the Wi-Fi mesh: the R4S has no radio, and the other house nodes do not run the mesh on their radios. If all three are down, the barn, the
    garage/shed and the master-bedroom Luma lose the house.
13. **A wired house node (`rt3200`, `luma`) has no Wi-Fi fallback.** It joins and works over its backhaul cable only; if the cable fails it is offline until fixed.
14. **The master-bedroom Luma (`lumamesh`) has no cable: the Wi-Fi mesh is its only link.** It must be in range of a mesh radio: the washroom unit
    indoors, or the barn and garage/shed CF-EW72s through its window. Flashing it with the plain `luma` image would leave it unable to join.

15. **After re-flashing, resetting or replacing a unit that had already joined, run `script/removenode.sh <N>` on the R4S** (N = its old number,
    or click its red dot in the monitor tab). That frees the number and makes the hub forget the unit's old SSH host key; without it the hub refuses
    to talk to the unit at its old address, and numbers run out: there are 16 (`.2` to `.17`), and a fresh node waits at `.19` until one is free.
16. **Change the Wi-Fi or mesh name or password only when every node is switched on and listed green.** The hub refuses the change while a node it
    knows is unreachable, prepares it on every node, and only then lets them all switch together about a minute later. A node that misses a mesh
    change can only be fixed on site. With many nodes, run the command on the R4S itself (`script/setapssidpw.sh`, `script/setmeshssidpw.sh`) rather than
    from the monitor tab: the web page gives up after 60 seconds, and the hub talks to the nodes one after another. Afterwards put the new values in your secrets file and rebuild the local images, or the next node you flash
    comes up with the old ones.
17. **The web interface is at `https://192.168.2.N`.** The browser warns once per node about the certificate (each node makes its own, nobody signed it):
    accept it. The address without the `s` still answers, but then the password crosses the Wi-Fi readable by anyone who has the Wi-Fi key.

## 1. Prepare (once, on your build machine)
**Two machines.** The *build machine* compiles images (hours of CPU, about 30 GB of disk, Linux or WSL2). The *flashing laptop* (section 2b) carries
the images to each unit. They can be the same Linux laptop. Copy the finished images to the laptop on a USB stick or with `scp`; never by a cloud
drive or chat, because they contain your keys.

1. Secrets file (outside the repo): see README, "Building images". **Pick new keys.** The old ones are in git history.
   `docs/handoff/BUILD-FLASH-laptop.md` has a snippet that asks for the values without showing them and makes the mesh key at random.
   Use a new Wi-Fi name for the cutover, not the old mesh's: both run side by side for a while, and one name with two passwords makes every
   phone fail against whichever it hears. Leave the mesh name `HaasMesh` as built.
   `ROOT_PW` is required: a node without a root password lets any device on your network in as root, so the build stops without it.
   **With `SSH_PUBKEY` set, a node takes no SSH passwords: you log in to nodes with that key** (the R4S and each node's web page still
   take the root password). Add `RECOVERY_PUBKEY` (a second key kept offline) so a lost key is not a re-flash. See `docs/LOCKDOWN.md`.
   Add the other presets there too (`SSH_PUBKEY`, `AP_SSID`, `TIMEZONE`): then every node comes up with its root password,
   your SSH key, the real Wi-Fi name and the time zone already set, and the hub can command the nodes from the first boot.
2. Signing key (not needed for the first flash, required for self-update later). `usign` is built with OpenWrt: after the first `make` it is at
   `staging_dir/host/bin/usign` in the openwrt directory, so do this step after your first build and before the builds you will flash.
   `usign -G -c "haasmesh firmware" -s firmware.sec -p firmware.pub`, keep `firmware.sec` private,
   put `firmware.pub` at `etc/haasmesh/firmware.pub` in the repo and **commit it before you build any image**
   (an image only trusts the key that was in the repo when it was built).
3. Build the seven LOCAL images for the first flash (README has the exact commands). The build names are `rt3200`, `rt3200mesh`, `luma`, `lumamesh`, `ea8300`, `ew72`, `r4s`.
   - `rt3200mesh` is for the one RT3200 in the server/mud room; `rt3200` is for the other two. Both builds write a file with the same name, so copy
     the first image away (for example to `rt3200mesh-sysupgrade.itb`) before building the second, and label the unit.
   - `lumamesh` is for the Luma in the master bedroom (no cable); `luma` is for the cabled Lumas. Same file name again: copy and label.
   - `export HAASMESH_VERSION=$(date -u +%Y%m%d%H%M)` once, and use the same value for all seven builds.
   - The `r4s` image goes onto an SD card (section 3e). It has no Wi-Fi keys but does hold the mesh-management private key: keep it as private as the others.
   - Run `make` once per device. Re-run `setupnodebuild.sh <device>` before each build (it resets `files/` and `.config`).
   - **CF-EW72:** it has the least flash. Today's image uses about three quarters of it; if a build ever says the image is too big, tell me
     (the comment in `etc/config/diffconfig_ew72` says what has to change).
   - The washroom RT3200 gets `rt3200mesh`, like the server/mud-room one. Label every image file and every unit with its build name.
   - Local image files carry `local-keys-inside` in their names. The signing script refuses them, so they cannot end up in a release by mistake.
   - Images land in `bin/targets/*/*/` as `*-squashfs-sysupgrade.*`. Keep one per device type.

## 1a. The old mesh: inventory and first contact
Do this before anything is flashed. It tells you what each unit runs and proves you can get into every one of them.
1. **You need, for the old mesh:** its Wi-Fi name and password, and the root password of its nodes. If a root password is lost, that unit needs a
   5+ second reset before it can be flashed; what an old-firmware unit does after a reset (address, Wi-Fi name) is **[unverified]**, so reset one
   only when you are next to it with a cable.
2. **Old OpenWrt needs two extra ssh options.** The old nodes run OpenWrt 19.07-era `dropbear`, which only offers the `ssh-rsa` signature that
   current OpenSSH switches off by default. Without the options you get "no matching host key type found". **[from the OpenSSH release notes; unverified on your units]**
   ```bash
   OLD="-o HostKeyAlgorithms=+ssh-rsa -o PubkeyAcceptedAlgorithms=+ssh-rsa"
   ssh $OLD root@192.168.2.1                 # the old hub; from a laptop on the old Wi-Fi or a client port
   scp -O $OLD <image> root@<node-ip>:/tmp/  # the same options when copying an image to an old node
   ```
   The new firmware needs neither option. If it turns out the old hub is the R4S itself on FriendlyWrt, plain `ssh root@192.168.2.1` works.
3. **Inventory.** On the old hub (send me the output; it contains no passwords):
   ```bash
   /root/script/nodes.sh; for n in $(/root/script/nodes.sh); do echo "== $n"; ssh $n 'cat /tmp/sysinfo/board_name; grep DISTRIB_RELEASE /etc/openwrt_release; uci -q get wireless.ap_2g_1.ssid'; done
   ```
   A node that answers `root@192.168.2.N's password:` and then "Permission denied" does not have the hub's key and has a different root
   password. Identify it another way: `ping -c1 192.168.2.N; grep "192.168.2.N " /proc/net/arp` on the hub prints its MAC address, which is also on
   the unit's label. To flash it you need its own root password, or a 5+ second reset next to it (step 1).
   Write on each unit: its room, its model, its old address, and the image it will get (`rt3200`, `rt3200mesh`, `luma`, `lumamesh`, `ea8300`, `ew72`).
   **What yours showed (30 December 2026).** The full table is in `docs/handoff/README.md`. In short:
   - RT3200s, snapshot r17341 (2021): `.1` mud/server room (the old hub), `.2` living room, `.3` washroom. All cabled.
   - EA8300s, 19.07: `.5` in the garage/shed and `.6` in the barn, both reaching the house by radio at 220-255 of 255. `.6` took its address late:
     before that it showed in `batctl o` only as a bare MAC address.
   - CF-EW72s: only `.8` (garage/shed roof) is on the mesh, cabled to `.5`. **The house roof one and the barn one are absent**, probably without power.
     The good news in that: the garage/shed roof unit can be flashed from the ground through `.5`, and the barn one is within reach.
   - Lumas, snapshot r14933 (2020): `.12` master bedroom (radio only), `.14` and `.15` cabled. They refuse the hub's key but accept their own
     root password (the one their web page takes). A fourth, #11, is unpowered and goes to the centre of the house on a cable.
   - Gateway: the R4S on FriendlyWrt at `192.168.2.251`. Its WAN port has a public address straight from the modem, so nothing clashes with
     `192.168.2.x` or `192.168.3.x`; the R4S is the only firewall, and the new card will probably be given a different public address.
   - **Lessons from that evening:** a unit that vanishes while cables are being moved is usually an unseated connector, at either end. A
     switch port can show traffic while the cable carries no mesh: on the old firmware only one Luma socket is a mesh port (`eth0` on `.14`,
     `eth1` on `.15`), and the other is a client port.
   - **The scan** (on the old hub; `[lan4]` = by cable, `[mesh0]` = by radio, the number in brackets is quality out of 255):
     `for n in 1 2 3 5 6 8 11 12 14 15; do ping -c1 -W1 192.168.2.$n >/dev/null && echo "$n up" || echo "$n DOWN"; done; batctl o | grep '^ \*'; batctl n`
4. **Back up** each old node as rule 5 says, and note the modem's own address. If the modem hands out `192.168.2.x` or `192.168.3.x` addresses to the
   R4S, tell me first: both ranges are used inside the mesh.

## 1b. Rack switches (before any node is cabled to them)
The R4S sends two separate networks down its one LAN cable. The switch splits them onto different ports.

| VLAN | What | Where |
|---|---|---|
| 10 | LAN: wired clients, switch management | LAN ports, untagged |
| 20 | Backhaul: batman-adv mesh traffic only | backhaul ports, untagged |
| 10 + 20 tagged | Trunk | the R4S port and switch-to-switch links |

EdgeSwitch port map (change it if you like, then keep the diagram on the rack up to date):

| Ports | Use | PoE |
|---|---|---|
| 1 | Trunk to the R4S LAN socket | off |
| 2 | Trunk to the TL-SG1024DE (only if used) | off |
| 3-12 | Backhaul: one port per house node | off |
| 13 | Backhaul for the house CF-EW72 | 802.3af/at ("auto") |
| 14-16 | Spare backhaul, **switched off** until needed | off |
| 17-48 | LAN: PCs, printers, the TL-SG1016 | off |

**Why the frame size must be raised.** The backhaul carries packets of up to 1560 bytes. On the wire that is 1560 + 14 (header) + 4 (checksum) = 1578 bytes,
and 1582 with a VLAN tag on the trunk. The switch default is 1518, so it would drop full-size packets while small ones (pings, the mesh's own
housekeeping) still pass: Wi-Fi connects, pages hang. Set 9216 on every trunk and backhaul port.

**Why ingress filtering must be on.** It is off by default, and then a port accepts frames tagged for VLANs it is not a member of. With it off,
VLAN membership alone does not keep LAN and backhaul apart.

**EdgeSwitch 48 750W.** It is second-hand, so trust nothing on it.
1. Hold reset for more than 10 seconds (factory defaults). Connect a laptop to any port. The switch asks for DHCP and otherwise answers at
   `192.168.1.2` (give the laptop `192.168.1.100/24`). Log in with `ubnt` / `ubnt` and **change the password at once**. Update the firmware.
2. **Before any router is plugged in**, check that no port is in 24 V passive PoE mode (`show poe port all`, or the PoE column of the port list in the web page).
   Passive mode puts 24 V on the cable whether or not the device wants it; the RT3200, EA8300, Luma and R4S are not built for that.
3. Configure it from the **serial console only** (RJ45 console port, 115200 baud, a USB serial cable; on the laptop
   `sudo apt install picocom`, then `sudo picocom -b 115200 /dev/ttyUSB0`, leave with Ctrl-A Ctrl-X; if the screen shows garbage try `-b 9600`).
   The console logs you out after some idle minutes: log in and type `enable` again before pasting. Not over ssh or the web page: the
   commands take every port out of VLAN 1 while the switch's own address is still there, so a network session dies half-way and a power
   cycle then discards everything. The commands follow the EdgeSwitch CLI Command Reference; firmware versions differ a little **[unverified on this unit]**.
   - Log in, then type `enable` yourself (it may ask for a password; pasting past that prompt would lose a line).
   - Paste `switch/edgeswitch-48.cli`. It ends with four tables. Check them before going on:
     `show vlan 10` and `show vlan 20`: ports 1-2 are tagged members of both; ports 17-48 are untagged members of 10 only; ports 3-16 of 20 only.
     `show vlan port all`: ingress filtering is enabled on every port.
     `show poe port all`: only port 13 is in mode auto; every other port is shut down; none is in 24 V passive mode.
   - Ports 14-16 are switched off, so an unused backhaul socket is not a way into the mesh. To use one: `configure`, `interface 0/14`,
     `no shutdown`, `exit`, `exit`, `write memory confirm`.
4. **Management last, typed by hand.** Type the lines of `switch/edgeswitch-48-management.cli` one at a time (do not paste: the first line may ask
   "Are you sure you want to continue? (y/n)", and a pasted next line would answer it wrongly). Answer `y`. `show network` must then show
   `192.168.2.250` and management VLAN 10. `write memory confirm` saves the configuration; without it a power cut undoes everything.
   Reach the switch afterwards at `192.168.2.250` from a LAN port (17-48).
5. Ports 49-52 (SFP) stay in VLAN 1 and refuse tagged frames. Use them, with fiber, if a building is ever linked by cable (for example garage to shed through the conduit).

**TL-SG1024DE (optional).** Not needed while the EdgeSwitch has free ports. Before the cutover the R4S itself sits at `192.168.2.251` on FriendlyWrt,
so do not give this switch that address until the R4S runs from its new card (then it is `192.168.2.1`). If used: in its web page enable 802.1Q VLAN, port 1 tagged member of
10 and 20 (to EdgeSwitch port 2), ports 2-8 untagged members of 20 with PVID 20, ports 9-24 untagged members of 10 with PVID 10, remove every port
from VLAN 1, give it `192.168.2.251`, set a strong password. It has no PoE. Its listed frame size (9-10 KB) is above what we need, but pass the
large-packet test in section 4 through it before trusting it **[unverified]**.

**TL-SG1016.** Unmanaged: it can carry only one network. Plug it into a LAN port. If it has an "Isolation"/"Extend" switch, leave that off.

**PoE.** Only the house CF-EW72 is powered by the switch (802.3af/at; check that its label says so before unplugging its injector **[unverified]**).
The CF-EW72s in the barn and the garage/shed keep the supplies they have. The CF-EW72's Ethernet ports are 10/100, so its wired link is 100 Mbit/s.

## 2. Bench island (before touching the live mesh)
Goal: prove the images, the switch setup and the port layout on units you can reach, before the live mesh depends on them.
The R4S is today's gateway, so testing its new card means a short internet outage: pick a quiet moment.

**A bench unit does not go back.** Once flashed it has new firmware and new keys and cannot rejoin the old mesh, so the place it came from has
no Wi-Fi until the cutover. Choose the bench units with that in mind: house units whose rooms can do without for a few days, and the EA8300 +
CF-EW72 pair of ONE outbuilding (that building is offline until section 5 is done; the other outbuilding keeps working on the old mesh only
as long as it can still reach an old house node). Only the R4S can go back, by putting its old card in.

**Your bench units, cheapest first:**
- **Luma #11**, which is unpowered today: it costs nothing. Use it to see the Luma dry-run answer and flash before touching the three in service.
- **A CF-EW72 that is absent from the old mesh** (two are), once it has power again and its PoE label is read. It carries nothing today.
- **The living-room RT3200 (`.2`)** for the bootloader-installer step (3a): it is the only RT3200 without a mesh role.
- **There is no spare EA8300.** Both are in service, so the two-stage migration (3b) is first done at the cutover, one outbuilding at a
  time, with the other still running. Read 3b twice beforehand.
1. Set up the **EdgeSwitch** (section 1b) on the bench.
2. Boot the **R4S** from the new card (section 3e) with its WAN on the modem and its LAN on switch port 1. It is the hub (`192.168.2.1`) at once.
   If it does not boot, put the old card back and stop: everything below needs a working hub.
3. Flash one **RT3200** with the `rt3200` image (section 3a) and cable `lan3` to a backhaul port. It must come up as `192.168.2.2`.
   Without the cable it cannot join at all: it has no mesh radio.
4. Flash one **EA8300** (3b), one **Luma** (3c) and one **CF-EW72** (3d) the same way.
5. Run the checks in section 4 on each, including the radio, large-packet and isolation checks.
   Then pull the EA8300's backhaul cable: within a minute or two it must still reach `192.168.2.1`, now over its own mesh radio.
6. **Prove the one mesh link that mixes radio makes.** Flash the server/mud-room RT3200 with `rt3200mesh` and cable it. On the bench CF-EW72 run
   `iw dev mesh0 station dump | grep -E "Station|mesh plink|tx bitrate"`: the RT3200 and the EA8300 must each show `mesh plink: ESTAB`.
   Then pull the CF-EW72's cable and `ping 192.168.2.1` from it: the answer now comes over `mesh0` alone.
   This is the first time an RT3200 (MediaTek radio) meshes with the CF-EW72 and EA8300 (Qualcomm radios, `ath10k-ct` driver) at 40 MHz with
   SAE, and the CF-EW72 and EA8300 mesh radios carry nothing else, so if peers never reach `ESTAB`, stop and tell me **[unverified]**.
   Do the same with a Luma flashed as `lumamesh` and left without a cable: it must join (an address in `.2`-`.17`) over the mesh alone.
   With the `AP_SSID` preset, bench nodes broadcast your real Wi-Fi name as soon as they join. If the old mesh is still running nearby under the
   same name, phones may hop onto the bench: build the bench images without `AP_SSID`, or keep the bench short.
7. To pause and run the old setup again: power off the bench nodes and put the old card back in the R4S, **with its LAN cable back where it was**
   (the old switch or a LAN port 17-48: switch port 1 only carries tagged traffic, which FriendlyWrt does not send). The flashed bench units stay off.

Do not put bench nodes on the production switch until the old mesh is retired: a node on the same wire as old nodes
joins the old batman mesh and can take a DHCP lease from the old hub **[unverified; expected from how batman-adv works]**.
A freshly flashed node does not hand out DHCP leases itself: the image ships with `dhcp.lan.ignore=1` and only the hub enables it.

## 2b. Flashing laptop setup (Lubuntu / Ubuntu)
Any Linux laptop works. Lubuntu is Ubuntu underneath, so the steps are the same.
```bash
sudo apt install openssh-client network-manager
```
- **Wired client port.** A freshly flashed node serves no DHCP, so give the laptop a fixed address. Find your wired device with `nmcli device status` (for example `enp3s0`), then:
  ```bash
  nmcli connection add type ethernet ifname enp3s0 con-name haasbench ipv4.method manual ipv4.addresses 192.168.2.100/24 ipv6.method ignore
  nmcli connection up haasbench          # undo later: nmcli connection delete haasbench
  ```
  The graphical way is `nm-connection-editor`: IPv4 tab, Method "Manual", address `192.168.2.100`, netmask `255.255.255.0`. The `nmcli` lines are **[unverified here: no NetworkManager in my sandbox]**.
- **Luma over Wi-Fi** (it has no wired client port): same idea, with a fixed address because the node gives out no leases.
  ```bash
  nmcli connection add type wifi ifname wlp2s0 con-name haaswifi ssid HaasMeshNewNode wifi-sec.key-mgmt wpa-psk wifi-sec.psk '<your AP_KEY>' ipv4.method manual ipv4.addresses 192.168.2.100/24 ipv6.method ignore
  nmcli connection up haaswifi
  ```
- **Delete the `haasbench` profile before the isolation tests in section 4 and before normal use** (`nmcli connection delete haasbench`): with a
  fixed address the laptop cannot show whether a port hands out DHCP addresses.
- **Every freshly flashed node is `192.168.2.19` with a new SSH host key.** The second time you connect, `ssh` refuses with "REMOTE HOST IDENTIFICATION HAS CHANGED".
  After each flash run `ssh-keygen -R 192.168.2.19`, then connect again. (Tested: this removes the stale entry.)
- **Use `scp -O`.** Ubuntu 24.04 ships OpenSSH 9.6, whose `scp` speaks SFTP by default, and OpenWrt has no SFTP server. `-O` selects the old protocol (tested: accepted by 9.6).
- A fresh node built without `ROOT_PW` has no root password, and its own login banner says so; `ssh root@192.168.2.19` logs straight in **[unverified on hardware]**.
  Built with `ROOT_PW` it asks for that password, unless your `SSH_PUBKEY` is on the laptop you connect from.
- Windows: build inside WSL2 Ubuntu with the repo in the Linux filesystem (not `/mnt/c`), and do the flashing from the Linux laptop. `.gitattributes` keeps shell scripts LF so a Windows checkout does not break them. Windows is otherwise not covered here.

## 3. Flashing each device
Reach a node by laptop: plug into a **client** port with a static address like `192.168.2.100/24` (setup in section 2b), then `ssh root@<ip>`.
A unit still on the **old** firmware needs the `$OLD` options from section 1a on both `ssh` and `scp`.
After every flash of a node at `192.168.2.19`, run `ssh-keygen -R 192.168.2.19` first, or ssh refuses (new host key). The same goes for
`192.168.2.1` the first time you meet the R4S on its new card: `ssh-keygen -R 192.168.2.1`.
Copy the image with **`scp -O`** (OpenWrt has no sftp server, and modern `scp` needs `-O`):

```bash
scp -O bin/targets/<target>/<subtarget>/<image> root@<node-ip>:/tmp/
ssh root@<node-ip>
cat /tmp/sysinfo/board_name          # confirm the model
sysupgrade -T -n /tmp/<image>        # dry run with the flash options: silence = accepted (see 3a-3d for the exceptions)
sysupgrade -n -v /tmp/<image>        # flashes and reboots; the ssh session will drop
```

**Which image is on this unit?** `uci -q get wireless.mesh0.mode` prints `mesh` on a mesh image (`rt3200mesh`, `lumamesh`, `ew72`, `ea8300`) and
nothing on a plain `rt3200` or `luma`. Flashed the wrong one? Flash the right local image over it with `sysupgrade -n`, then `removenode.sh` (rule 15).

### 3a. Belkin RT3200 (`linksys,e8450-ubi`)
- Client ports: `lan1`, `lan2`. Backhaul: `lan3`, `lan4`. WAN: `wan`.
- `sysupgrade` refuses a **major** layout mismatch even with `-n`, and the real fix is the bootloader, so `-F` would make it worse. Never force it here.
- The 25.12 image declares flash-layout version 2.0. A unit still on the old layout declares 1.0, so `sysupgrade -T` fails with
  "SPI-NAND flash layout changes require bootloader update. Please run the UBI installer version 1.1.0+". That check exists in the
  OpenWrt source (`lib/upgrade/fwtool.sh`) but I have not seen it fire on a real unit. If it fires: stop, do not use `-F`, and run the OpenWrt
  UBI installer for the E8450 first **[unverified; follow the OpenWrt E8450 page, I have not tested that procedure]**.
  **Expect this on all three of yours:** they run snapshot `r17341` (mid-2021), which is years older than the layout change in OpenWrt 24.10. What the OpenWrt page describes, as far as I
  know it: download the current "UBI installer" release (`...-initramfs-recovery-installer.itb`, version 1.1.0 or later) from the project the
  page links to, flash that file with `sysupgrade` from the running system, let the unit reboot into the installer, which rewrites the bootloader
  and layout by itself, then flash the haasmesh image from there. It rewrites the bootloader, so: on the bench, one unit first, power from a
  socket nobody will bump, and read the page's own warnings before starting. Tell me what the dry run printed before you do it.
- A unit whose board name is `linksys,e8450` (no `-ubi`) is on the old layout and cannot take this image at all. Stop.
- Leave `wan` empty. The R4S is the hub.
- Into the rack switch: one cable, from `lan3` or `lan4`, to a backhaul port.
- **Which image:** `rt3200mesh` on the unit in the server/mud room (it keeps the Wi-Fi mesh as a second landing point for the outbuildings)
  and on the washroom unit; `rt3200` on the third (clients on both radios, no Wi-Fi mesh).

### 3b. Linksys EA8300 (`linksys,ea8300`): two flashes from 19.07, and a bootloader setting
The 25.12 kernel no longer fits the old 3 MB kernel partition. The image declares `compat_version 2.0` and carries this instruction itself:
set the U-Boot variable `kernsize`, then install the **factory** image (not the sysupgrade image) with `-n -F`.

**That instruction does not work from 19.07 or 21.02.** Checked in the OpenWrt source: the factory image starts with the FIT magic `d00dfeed`,
and `/lib/upgrade/linksys.sh` only learned to write that format in 22.03. On 19.07.4 the command writes **nothing**, but it has already
switched the boot slot, so the unit reboots into whatever is in the other slot (old OpenWrt or Linksys stock) and looks "flashed" when it is not.
So a 19.07 unit goes through OpenWrt 22.03.7 first (the last release with the old kernel size that can write a factory image).
Do this on ONE unit first **[the whole of 3b is unverified on a real unit; it follows from reading the source of 19.07.4, 22.03.7 and 25.12.7]**.

**Which case am I?** On the running node: `grep -c d00dfeed /lib/upgrade/linksys.sh`. `0` = do step A, then step B. `1` or more = step B only.

**Step A (19.07/21.02 only): go to stock OpenWrt 22.03.7.**
1. `cat /tmp/sysinfo/board_name` must print exactly `linksys,ea8300`.
2. On the build machine, download and check the official image:
   ```bash
   wget https://downloads.openwrt.org/releases/22.03.7/targets/ipq40xx/generic/openwrt-22.03.7-ipq40xx-generic-linksys_ea8300-squashfs-sysupgrade.bin
   sha256sum openwrt-22.03.7-ipq40xx-generic-linksys_ea8300-squashfs-sysupgrade.bin
   # must print a0f726a69c43627df0b416d58cd9cc8fa71661691187ea4d7e0f11574be3fe82
   ```
3. `scp -O` it to the node's `/tmp`, then `sysupgrade -T -n /tmp/<file>` (silence = accepted, no `-F` here), then `sysupgrade -n -v /tmp/<file>`.
4. It comes back as **stock OpenWrt, not haasmesh**: address `192.168.1.1`, DHCP on, Wi-Fi off, no root password.
   Plug the laptop into a LAN socket and take an address by DHCP (`nmcli connection down haasbench`, or set `192.168.1.100/24`),
   then `ssh-keygen -R 192.168.1.1; ssh root@192.168.1.1`. Confirm: `grep DISTRIB_RELEASE /etc/openwrt_release` prints 22.03.7, and the "which case" check now prints `1`.

**Step B (on 22.03 or later): kernsize, then the haasmesh factory image.**
1. `cat /tmp/sysinfo/board_name` must print exactly `linksys,ea8300`.
2. `fw_printenv kernsize` must print the variable without errors (`uboot-envtools` is part of the stock 22.03.7 image). If it errors, STOP.
3. `fw_setenv kernsize 500000`, then confirm `fw_printenv kernsize` prints `kernsize=500000`. If either step fails, STOP and do not flash.
4. Copy the **factory** image `openwrt-*-linksys_ea8300-squashfs-factory.bin` (about 16 MB) to `/tmp` with `scp -O`. Do **not** use the `...-sysupgrade.bin` file here.
5. `sysupgrade -n -F -v /tmp/<the factory image>`. The force flag is what the image's own message requires.
   On a serial console the log contains `writing "..." factory image to "kernel"` (or `"alt_kernel"`). Over ssh the session usually drops before
   that line appears, so the proof is step 6: what the unit is when it comes back.
6. Wait several minutes. It comes back as a fresh haasmesh node at `192.168.2.19` (switch the laptop back: `nmcli connection up haasbench`).
   **No answer does not mean it is dead:** which sockets are client ports is unverified (below), so try each of the four LAN sockets in turn, and
   look for the Wi-Fi name `HaasMeshNewNode` (password = your `AP_KEY`; section 2b). Then `grep DISTRIB_RELEASE /etc/openwrt_release` must print 25.12.7.
   If it answers at `192.168.1.1` as 22.03.7 instead, nothing was written: repeat step B from its step 2 and tell me.
   If it does not come back, do not keep power-cycling blindly: tell me what the LEDs do. Linksys units normally fall back to the other firmware slot after three failed boots, but I have not verified that for this model.

After this the unit is on layout 2.0, and later 25.12 updates use the normal sysupgrade image (`script/updatefirmware.sh`) with no force.
- Port mapping is **[unverified]**: I set `lan1`, `lan2` = backhaul and `lan3`, `lan4` = clients. After the first boot, plug a cable
  into one socket at a time and run `ip -br link`; see which `lanN` shows `UP`. If it is backwards, swap the names in
  `etc/config/network_ea8300` and rebuild.

### 3c. Luma WRTQ-329ACN (`luma,wrtq-329acn`)
- It has **no wired client port** (both `lan` and `wan` are backhaul). Reach a bench unit over Wi-Fi:
  join the SSID `HaasMeshNewNode` (password = your `AP_KEY`), then `ssh root@192.168.2.19`.
- Current firmware version is unknown, so dry-run first (`sysupgrade -T -n`). A unit already on a 25.12-era firmware passes silently. An older one
  says the device is "not supported by this image" with "Image version mismatch ... force required" (swconfig to DSA), and these three checks apply before `-F -n`
  (board name exactly `luma,wrtq-329acn`, the `luma_wrtq-329acn` image, nothing else in the message) **[unverified on a real unit]**.
- The three in service refuse the old hub's key but accept `ssh root@192.168.2.N` with their own root password, so no reset is needed.
- On the OLD firmware only one of the two sockets carries the mesh (`eth0`); the other is a client port, and a cable there shows traffic on the
  switch but no mesh link. On the new image both sockets are backhaul, so either works.
- **Which image:** `luma` on a Luma that has a backhaul cable to the switch; `lumamesh` on the master-bedroom Luma, which has none.
- With `luma`, its Wi-Fi is for clients only. It joins the hub through a backhaul cable, so cable it to a backhaul port of the switch before expecting an address other than `.19`.
- With `lumamesh`, its 5 GHz radio carries the mesh and clients together on channel 149, and the mesh is its only way to the hub. Before relying on it,
  check in place: `iw dev mesh0 station dump | grep -E "Station|signal avg|mesh plink"` must show at least one peer in `ESTAB` with a signal better
  than about -70 dBm (peers weaker than -75 dBm are refused). Its expected peers: the washroom unit (closest indoors), the barn CF-EW72 through
  the window, and perhaps the garage/shed CF-EW72 and the house CF-EW72. If it shows none, tell me which units are near it.
- The LED ring is controlled by `i2cset`; if it stays dark after boot, check `i2cdetect -y 2` **[unverified]**.

### 3d. COMFAST CF-EW72 (`comfast,cf-ew72`)
- `eth0` = PoE/uplink = **backhaul**. `eth1` = client port. Both are 10/100 ports.
- Which physical jack is `eth0` is **[unverified]**. On the first flashed unit, with only the PoE cable plugged in, run over Wi-Fi or `eth1`:
  `cat /sys/class/net/eth0/carrier` must print `1`. If it prints `0` the names are swapped: tell me before going on.
- Its 5 GHz radio carries the mesh link only (channel 149). Wi-Fi clients near it connect on 2.4 GHz.
- House unit: `eth0` to EdgeSwitch port 13 (PoE from the switch). Barn and garage/shed units: `eth0` through their own PoE supply to a backhaul port
  (`lan1` or `lan2`) of the EA8300 there. **Flash the CF-EW72 before that cable goes in** (rule 8).
- **Flash the other two indoors before mounting.** Power through the PoE injector into `eth0`; connect the laptop to `eth1`
  (the client port), because `eth0` is a batman port, not a bridge port.
- **Two of the three were absent from the old mesh in December 2026** (the house roof one, and the barn one that belongs with the EA8300 at `.6`),
  probably unpowered. Check the bottom end of each cable: injector plugged in and lit. Read the injector's label there: `48V` or `802.3af/at`
  means the EdgeSwitch can power the unit later; `24V` or `passive` means it keeps its own injector and must never go into a PoE switch port.
  A unit that powers up but does not join the old mesh within a few minutes has to come down and be flashed by cable.
- The one already on a roof: flash it remotely over the old mesh with the same commands (plus the `$OLD` options of section 1a). It then leaves
  the old mesh for good and is unreachable until its cable is in switch port 13 and the R4S is up, and the outbuildings lose the old mesh if it
  was their link. So this is the **first step of cutover day** (section 5, step 1), not something to try earlier.

### 3e. NanoPi R4S, 1 GB model (`friendlyarm,nanopi-r4s`): new SD card, not sysupgrade
The whole of 3e is **[unverified on a real unit]**: the image builds, but only your board can show that it boots.
- **Only for the 1 GB model.** On the running FriendlyWrt, `free -m` shows a total near 950. The image carries a bootloader patch for the 1 GB
  (DDR3) model and does not start a 4 GB one.
- **Do not use `sysupgrade`.** FriendlyWrt calls the board `friendlyelec,nanopi-r4s`; the image accepts `friendlyarm,nanopi-r4s` and is refused. Never force it.
- **Use a new SD card and keep the old one untouched.** Putting the old card back is the way back to today's gateway. Any card of 1 GB or more will do.
- **The image file and the card it is written to hold the mesh-management private key** (root on every node) and your root password hash.
  Never upload the image, and wipe or destroy the card when you retire it.
- If your modem hands the R4S a WAN address in `192.168.3.x` or `192.168.2.x`, tell me first: both ranges are used inside the mesh.

1. Build the image from source (README): `bin/targets/rockchip/armv8/openwrt-*-friendlyarm_nanopi-r4s-squashfs-sysupgrade.img.gz`.
2. Put the new card in a reader on the build machine and find its name. **Writing to the wrong device erases that disk.**
   ```bash
   lsblk -o NAME,SIZE,MODEL,TRAN        # the card is the one that appears when you plug it in, e.g. sdb
   ```
3. Write the image (replace `sdX`; `gzip` may say "trailing garbage ignored", which is expected for OpenWrt images):
   ```bash
   gunzip -c openwrt-*-friendlyarm_nanopi-r4s-squashfs-sysupgrade.img.gz | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress
   sync
   ```
4. Power the R4S off, swap the cards, label the old one. WAN socket to the modem, LAN socket to EdgeSwitch port 1. Power on and wait two minutes.
   The WAN MAC address is new, so if it gets no internet address, power-cycle the modem.
5. Reach it from a laptop on a LAN port of the switch (it hands out addresses): `ssh root@192.168.2.1`.
   If the switch is not set up yet, cable the laptop straight to the R4S LAN socket, give the laptop `192.168.3.100/24`, and use `ssh root@192.168.3.1`.
6. Checks on the R4S:
   ```bash
   cat /tmp/sysinfo/board_name; free -m | head -2            # friendlyarm,nanopi-r4s, about 950 MB
   passwd                                                    # only if you built without ROOT_PW
   ip -br addr show br-lan; ip -br addr show eth1            # 192.168.2.1/24 and 192.168.3.1/24
   ip link show eth1.20 | grep -o "mtu [0-9]*"               # mtu 1560
   uci show network | grep macaddr                           # five lines; note them
   batctl if                                                 # eth1.20: active
   ifstatus wan | grep '"address"'                           # an address from the modem
   ```
   Reboot twice and compare the `macaddr` lines (five with the bridge) and `ip -br link`: the addresses of `eth0`, `eth1`, `eth1.10`, `eth1.20` and `br-lan` must not change.
   Ignore `bat0`: batman-adv gives it a new random address on every boot, on every node.
7. **If it does not boot** (no LEDs after power-on, or the SYS LED never starts blinking, and no answer at either address after five minutes):
   put the old card back and tell me. A USB serial adapter on the debug pins (1500000 baud, 3.3 V) shows what the bootloader says; without one there is
   nothing more to see. The fallback is a FriendlyWrt-based build, which is separate work.
- A 5+ second reset, or "Reset node(s) to factory state" (which includes the hub), returns the R4S to what its **installed image** holds.
  On the card you wrote from a local image that is a complete hub. After it has updated itself to a release image, a reset leaves it routing,
  but with **no root password and no mesh-management key**, so it can no longer command the nodes. Recover by writing the card again from your
  local image, or copy `~/.haasmesh-meshkey` from the build machine to `/root/.ssh/id_rsa` on the R4S (mode 600) and set a password.
  Do not run `setpasswds.sh` in that state: it would create a new key that no node trusts.
- Later 25.12 updates use `script/updatefirmware.sh` like every other node (config kept).

## 4. First-boot checks (every unit)
```bash
cat /tmp/sysinfo/board_name; grep DISTRIB_RELEASE /etc/openwrt_release     # expect 25.12.7
passwd                                                                     # only if you built without ROOT_PW: set a root password right away
ip -br link                                                                # ports present; mesh0 on ew72, ea8300, rt3200mesh and lumamesh only
batctl if                                                                  # the backhaul ports, plus mesh0 where the device has one
batctl o | head                                                            # originators = other nodes visible
uci show network | grep -E "bat_eth|macaddr"                               # backhaul MACs start with 00:
cat /etc/haasmesh/version                                                  # the 12-digit HAASMESH_VERSION you built with
iwinfo | grep -E "ESSID|Mode|Channel"                                      # access points (and mesh0) up, on the channels in the table below
```
Pass: model matches, `batctl o` shows at least one other node, backhaul ports in `batctl if`, and the radios match this table:

| Unit | 5 GHz | 2.4 GHz |
|---|---|---|
| CF-EW72 | `mesh0` only, channel 149, 40 MHz | access point, 20 MHz |
| EA8300 | upper radio: `mesh0` only, channel 149, 40 MHz; lower radio: access point, channel 36, 80 MHz | access point, 20 MHz |
| RT3200 with `rt3200`, Luma with `luma` | access point only, 40 MHz, channel 36, 44 or 157 | access point, 20 MHz |
| RT3200 with `rt3200mesh`, Luma with `lumamesh` | `mesh0` + access point, channel 149, 40 MHz | access point, 20 MHz |

On a mesh unit, `iw dev mesh0 station dump | grep -E "Station|signal avg|tx bitrate"` lists its peers; the barn and garage/shed CF-EW72s should show
the house CF-EW72, and may show the server/mud-room RT3200 if its signal is stronger than -75 dBm there.

Channels are assigned when a node joins, from its number N in `192.168.2.N`: 2.4 GHz takes 1, 6, 11 and the 5 GHz client channel takes 36, 44, 157
for N mod 3 = 0, 1, 2. Note them here, and if two units near each other share a channel, change one with
`script/setchannels.sh <5 GHz> <2.4 GHz>` on that unit (`-` leaves a band alone). The 5 GHz choices are 36, 40, 44, 48, 157, 161, and only on
`rt3200` and `luma` units: a radio that carries the mesh is never re-channelled. `iwinfo` may show the other channel of a pair (40 for 36, and so on).
If more than 16 nodes ever join, the extra ones keep the starting channels (1 and 36).

| Node (192.168.2.N) | Unit and room | 5 GHz clients | 2.4 GHz |
|---|---|---|---|
| | | | |
| | | | |
| | | | |
| | | | |
(The R4S has no radio: `iwinfo` prints nothing. Its checks are in 3e.)

Wired nodes, once cabled to a backhaul port:
```bash
ip link | grep "mtu 1560"           # must list every Ethernet backhaul port that "batctl if" names
ping -c 3 -s 1472 192.168.2.1        # full-size packets (1472 + 28 = 1500 bytes) must get through the switch
iperf3 -c 192.168.2.1 -t 10          # roughly 900 Mbit/s on gigabit ports, 90 on a CF-EW72
```
If the small ping works and the `-s 1472` one does not, the switch is dropping large frames: recheck `mtu 9216` on the trunk and backhaul ports (section 1b).
A CF-EW72 or Luma reached only over Wi-Fi passes the large ping too; pull nothing to "test" that.

Isolation, once, with a laptop (replace `enp3s0`):
- On a **backhaul** port the laptop gets **no** DHCP address (`nmcli device show enp3s0 | grep IP4.ADDRESS` stays empty).
- On a **LAN** port it gets `192.168.2.x`, and `sudo tcpdump -i enp3s0 -c 5 ether proto 0x4305` stays silent for a minute (no mesh frames on the LAN).
- From outside (a phone on mobile data, or a port scan of your public address), the R4S answers ping and nothing else: no web page, no ssh.

Clock and IPv6, once, on the R4S (it has no clock battery, and HTTPS downloads fail while its date is wrong):
```bash
date -u                                   # within a minute of the real UTC time a few minutes after boot; if not, NTP is not reaching out
ip -6 addr show dev eth0 scope global     # empty: your provider gives no IPv6, nothing more to check
```
If the second command prints an address, repeat the outside test against that address: ping may answer, a web page and ssh must not.

## 5. Cut over the live mesh
Internet is down from step 2 until step 3 is done, and each place is without Wi-Fi from the moment its unit is flashed until it has joined.
The order matters: the two units that tie the Wi-Fi mesh to the wired side come first, the units that depend on the mesh come last.
Have ready: all images, every unit labelled with its image (section 1a), the bench passed (section 2).

1. **House CF-EW72 on the roof:** flash it over the old mesh (3d). From here on the old mesh is being taken apart.
   This needs the unit powered and listed on the old mesh; in December 2026 it was not (3d). If it cannot be brought back, skip this step and
   step 4: the outbuildings already reach the house through the RT3200s' own radios, and the roof unit is added later, flashed by cable.
2. **Rack.** If a router other than the R4S holds `192.168.2.1` today, power it off and unplug all its cables; it is flashed later like any other
   node. Unplug every cable of units that are still on old firmware from the switch area (rule 8). Install the configured EdgeSwitch.
   Move the R4S to the new card (3e): WAN to the modem, LAN to port 1. Check it is up at `192.168.2.1`.
3. **Server/mud-room RT3200** (`rt3200mesh`, 3a): flash, then cable `lan3` to a backhaul port, then section 4. Internet is back for wired clients
   and for Wi-Fi near this unit.
4. **House CF-EW72:** cable its `eth0` to switch port 13 and remove its injector. Confirm it is powered and listed in `batctl o` on the R4S.
5. **Washroom unit** (mesh variant for its model), then the **other cabled house units**, one at a time (rule 1): flash, cable its backhaul port to
   a backhaul port of the switch, run section 4 (its checks need the cable). The RT3200 that used to be the hub is flashed like the others.
6. **Master-bedroom Luma** (`lumamesh`, 3c), last in the house: it needs the mesh units of steps 3 to 5 running to join at all. Check its peers as 3c says.
7. **Barn.** First flash the CF-EW72 from the ground, while the old EA8300 next to it still runs: laptop on an EA8300 client socket,
   `ssh $OLD root@<the CF-EW72's old address>` (the old pair still talk to each other by cable), copy the `ew72` image, flash (3d). No ladder needed.
   Then unplug the cable between the two (rule 8) and bring the EA8300 to the bench: it needs the two-stage migration (3b) and its socket mapping
   confirmed, which should not be done for the first time in a barn. Label its backhaul sockets. Back at the barn, connect CF-EW72 `eth0` to the
   EA8300's backhaul socket. Check on the EA8300: `batctl o` lists the R4S, and a wired client reaches the internet.
   The barn CF-EW72 was not on the old mesh in December 2026, so it cannot be flashed through the EA8300 (`.6`) until it has power (3d).
   It is not on a roof: if it stays dark, take it down, flash it by cable on the bench, and put it back.
8. **Garage/shed.** The same, only after the barn works. Its CF-EW72 is on the roof, so flashing it through the old EA8300 first matters most here:
   if that flash is skipped, someone has to go up to it.
9. Check on the R4S: `script/foreachnode.sh 'cat /proc/sys/kernel/hostname'` must print `MaxwellMesh_N` for every node without asking for a password.
10. To change the Wi-Fi name or password later: `script/setapssidpw.sh '<ssid>' '<password>'` on the R4S, or the monitor tab (rule 16).
    Wi-Fi drops everywhere for a moment about a minute after the command. A node that has not joined yet shows the temporary name `HaasMeshNewNode`.
11. Move wired clients to the switch's LAN ports. Delete the laptop's `haasbench` profile. Print the port map and keep it at the rack.

Going back: the old SD card restores the R4S as it was, **with its LAN cable moved from switch port 1 to the old switch or a LAN port (17-48)**.
Nodes that were already reflashed cannot rejoin the old mesh (new keys, new firmware), which is why the bench island comes first.

## 6. If something goes wrong
- **Does not boot:** hold reset 5+ seconds. If still dead, use the device's recovery method (U-Boot/TFTP or serial) **[unverified per device]**.
- **Node reachable only at `192.168.2.19`:** it never found a parent. Check backhaul cables, then `batctl o`. An `rt3200` or `luma` unit can only join by cable; a `lumamesh` unit only over the mesh.
- **A house node went offline:** its backhaul cable or switch port. Only the server/mud-room RT3200 falls back to the Wi-Fi mesh.
- **The master-bedroom Luma went offline:** it lost its mesh peers. Check the washroom unit first, then the house CF-EW72 and the server/mud-room RT3200.
- **Dry-run complains:** stop. Do not force.
- **A fresh node stays at `192.168.2.19` although the hub is reachable:** all 16 node numbers may be taken by units that were re-flashed or
  removed. On the R4S: `cat /www/allnodes.txt`, then `script/removenode.sh <N>` for each number no unit uses any more (rule 15).
- **The hub says "Host key verification failed" for a node, or a monitor-tab action skips it:** that unit was re-flashed or replaced.
  `script/removenode.sh <N>` on the R4S; the unit re-registers within a minute if it is still running.
- **"NOT CHANGED" when changing the Wi-Fi or mesh settings:** a node is off or unreachable; the message names it (rule 16).
- **Unit flashed with the wrong image:** see "Which image is on this unit?" in section 3.
- **Whole mesh down:** check the R4S first (3e, step 6). It works standalone: a laptop on a LAN port of the switch, or cabled straight to its LAN socket (`192.168.3.1`), must reach it.
- **R4S dead:** put the old SD card back. The nodes keep their Wi-Fi up but have no gateway until an R4S with the new card is back.
- **Small pings work, pages hang:** the switch is dropping large frames; see the large-packet check in section 4.

## 7. After the migration
Publish signed firmware (README, "Signing firmware" and "Publishing a firmware release") so later updates run from the monitor tab.
Release images come from `setupnodebuild.sh --publish` builds made with `make EXTRA_IMAGE_NAME=release` (placeholders kept, radios off by default), never from the local images you flashed by hand.
Updates keep each node's own config; a node that is on a build older than the versioned releases is treated as version 0 and upgrades once.
Test the first release on ONE non-hub node (`script/updatefirmware.sh` on that node) before using the monitor-tab button.
The button (`script/updateall.sh` on the R4S) works in two steps: every node first downloads and checks its image, and only if all succeed do they
flash, the R4S last. So no node reboots while another is still downloading through it, and a failed download anywhere means nothing is flashed.
It runs in the background; "Show progress" prints where it is.

**Script updates are signed too.** After changing scripts in the repository: commit, then on the build machine
`script/signscripts.sh firmware.sec` and upload `scripts-release/*` as it tells you. "Update these scripts" on the monitor tab then installs that
release on every node. A push to GitHub alone changes nothing on the nodes.
After it reboots, `cat /etc/haasmesh/version` must print the new release version; running the updater again must answer "No new firmware".
