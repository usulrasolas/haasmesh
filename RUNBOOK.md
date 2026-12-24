# Reflash runbook: whole mesh to OpenWrt 25.12.7

Your fleet (from the `foreachnode.sh` output): 3x Belkin RT3200 (.1 hub, .2, .3), 2x Linksys EA8300 (.5, .6),
CF-EW72 outdoor (.8; you own 3), at least one Luma (.15 was unreachable), plus any nodes that are down.

Items marked **[unverified]** are things I could not test from here. Stop and check them on the first unit.

## 0. Rules that prevent most disasters
1. **One fresh node at a time.** Every freshly flashed node comes up as `192.168.2.19` (the "dummy node" address). Two at once will collide.
2. **Never flash a unit you have not identified.** Run `cat /tmp/sysinfo/board_name` first. Expected values: `linksys,e8450-ubi`, `linksys,ea8300`, `luma,wrtq-329acn`, `comfast,cf-ew72`.
3. **Always dry-run first, with the same options you will flash with:** `sysupgrade -T -n <image>`. Silence means the image is accepted.
   Anything else: read the message and follow the device's section below. `-F` switches the safety checks off, so it is allowed only in the two
   migrations described in 3b (EA8300 step B, factory image after the `kernsize` change) and 3c (Luma, after its checks). **Never** use `-F` on an RT3200.
4. **Use `-n`** (no config kept). Your old nodes are on 19.07 or old snapshots, so settings cannot carry over, and the new network config replaces them anyway.
5. **Keep the old image / a config backup** for each device type in case you need to go back: on each old node run `sysupgrade -b /tmp/old.tar.gz` and copy it off.
6. **Never upload a local image.** The images you flash by hand contain your Wi-Fi keys. Only `--publish` builds are safe to put on GitHub.
7. A reset of 5+ seconds on a running node erases its settings and password (your firmware's `rc.button/reset`), and so does
   "Reset node(s) to factory state" in the monitor tab. On a node that has since self-updated to a release image, the reset also leaves
   **Wi-Fi off** (release images hold no real keys): reach it by wire at `192.168.2.19` and re-flash a local image with `sysupgrade -n`.

## 1. Prepare (once, on your build machine)
1. Secrets file (outside the repo): see README, "Building images". **Pick new keys.** The old ones are in git history.
2. Signing key (not needed for the first flash, required for self-update later):
   `usign -G -c "haasmesh firmware" -s firmware.sec -p firmware.pub`, keep `firmware.sec` private,
   put `firmware.pub` at `etc/haasmesh/firmware.pub` in the repo and **commit it before you build any image**
   (an image only trusts the key that was in the repo when it was built).
3. Build the four LOCAL images for the first flash (README has the exact commands). The device names are `rt3200`, `luma`, `ea8300`, `ew72`.
   - `export HAASMESH_VERSION=$(date -u +%Y%m%d%H%M)` once, and use the same value for all four builds.
   - Run `make` once per device. Re-run `setupnodebuild.sh <device>` before each build (it resets `files/` and `.config`).
   - **CF-EW72:** if the build says the image is too big, drop the packages named in `etc/config/diffconfig_ew72`, rebuild.
   - Images land in `bin/targets/*/*/` as `*-squashfs-sysupgrade.*`. Keep one per device type.

## 2. Bench island (before touching the live mesh)
Goal: prove the images and the port layout on units you can reach, with the live mesh off.
1. Flash one **RT3200** first (section 3a). Give it a WAN uplink so it becomes the hub (`192.168.2.1`).
2. Flash one **EA8300** (3b) and join it to that hub.
3. Flash a **Luma** (3c) and a **CF-EW72** (3d) the same way.
4. Run the checks in section 4 on each. Confirm wired backhaul works between at least two of them.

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
- **Every freshly flashed node is `192.168.2.19` with a new SSH host key.** The second time you connect, `ssh` refuses with "REMOTE HOST IDENTIFICATION HAS CHANGED".
  After each flash run `ssh-keygen -R 192.168.2.19`, then connect again. (Tested: this removes the stale entry.)
- **Use `scp -O`.** Ubuntu 24.04 ships OpenSSH 9.6, whose `scp` speaks SFTP by default, and OpenWrt has no SFTP server. `-O` selects the old protocol (tested: accepted by 9.6).
- A fresh node has no root password, and its own login banner says so; `ssh root@192.168.2.19` should log straight in **[unverified on hardware]**. If it asks for a password, the unit is not fresh.
- Windows: build inside WSL2 Ubuntu with the repo in the Linux filesystem (not `/mnt/c`), and do the flashing from the Linux laptop. `.gitattributes` keeps shell scripts LF so a Windows checkout does not break them. Windows is otherwise not covered here.

## 3. Flashing each device
Reach a node by laptop: plug into a **client** port with a static address like `192.168.2.100/24` (setup in section 2b), then `ssh root@<ip>`.
After every flash of a node at `192.168.2.19`, run `ssh-keygen -R 192.168.2.19` first, or ssh refuses (new host key).
Copy the image with **`scp -O`** (OpenWrt has no sftp server, and modern `scp` needs `-O`):

```bash
scp -O bin/targets/<target>/<subtarget>/<image> root@<node-ip>:/tmp/
ssh root@<node-ip>
cat /tmp/sysinfo/board_name          # confirm the model
sysupgrade -T -n /tmp/<image>        # dry run with the flash options: silence = accepted (see 3a-3d for the exceptions)
sysupgrade -n -v /tmp/<image>        # flashes and reboots; the ssh session will drop
```

### 3a. Belkin RT3200 (`linksys,e8450-ubi`)
- Client ports: `lan1`, `lan2`. Backhaul: `lan3`, `lan4`. WAN: `wan`.
- `sysupgrade` refuses a **major** layout mismatch even with `-n`, and the real fix is the bootloader, so `-F` would make it worse. Never force it here.
- The 25.12 image declares flash-layout version 2.0. A unit still on the old layout declares 1.0, so `sysupgrade -T` fails with
  "SPI-NAND flash layout changes require bootloader update. Please run the UBI installer version 1.1.0+". That check exists in the
  OpenWrt source (`lib/upgrade/fwtool.sh`) but I have not seen it fire on a real unit. If it fires: stop, do not use `-F`, and run the OpenWrt
  UBI installer for the E8450 first **[unverified; follow the OpenWrt E8450 page, I have not tested that procedure]**.
- A unit whose board name is `linksys,e8450` (no `-ubi`) is on the old layout and cannot take this image at all. Stop.
- The hub is the RT3200 whose `wan` has a non-`192.168.2.x` address; it becomes `192.168.2.1` on its own.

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
   The log must contain `writing "..." factory image to "kernel"` (or `"alt_kernel"`). If that line is missing, nothing was written: stop and tell me.
6. Wait several minutes. It comes back as a fresh haasmesh node at `192.168.2.19` (switch the laptop back: `nmcli connection up haasbench`).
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
- The unit that rejected its password needs a 5+ second reset first.
- The LED ring is controlled by `i2cset`; if it stays dark after boot, check `i2cdetect -y 2` **[unverified]**.

### 3d. COMFAST CF-EW72 (`comfast,cf-ew72`)
- `eth0` = PoE/uplink = **backhaul** (to the indoor RT3200 in the outbuilding). `eth1` = client port.
- **Flash the other two indoors before mounting.** Power through the PoE injector into `eth0`; connect the laptop to `eth1`
  (the client port), because `eth0` is a batman port, not a bridge port.
- The one already on a roof: you can flash it remotely over the old mesh with the same commands, but it will leave the old mesh
  on the new key and stay unreachable until the new network is up around it. Do this last.

## 4. First-boot checks (every unit)
```bash
cat /tmp/sysinfo/board_name; grep DISTRIB_RELEASE /etc/openwrt_release     # expect 25.12.7
passwd                                                                     # set a root password right away
ip -br link                                                                # ports and mesh0 present
batctl if                                                                  # lists mesh0 plus the backhaul ports
batctl o | head                                                            # originators = other nodes visible
uci show network | grep -E "bat_eth|macaddr"                               # backhaul MACs start with 00:
cat /etc/haasmesh/version                                                  # the 12-digit HAASMESH_VERSION you built with
iwinfo | grep -E "ESSID|Mode"                                              # mesh0 and the AP up
```
Pass: model matches, mesh0 up, `batctl o` shows at least one other node, backhaul ports in `batctl if`.

## 5. Cut over the live mesh
1. Order: non-hub indoor nodes first, then outbuilding nodes, then outdoor EW72s, **hub last.**
2. After each unit: run section 4, then from the hub `script/setpasswds.sh '<password>'` to push your SSH key and password (run it once the unit appears in `script/nodes.sh`).
3. When every old node is replaced, flash the hub (3a), plug WAN in, and confirm the nodes re-attach.
4. Set the real Wi-Fi name and password: run `script/setapssidpw.sh '<ssid>' '<password>'` on the hub to replace the temporary `HaasMeshNewNode` SSID.

## 6. If something goes wrong
- **Does not boot:** hold reset 5+ seconds. If still dead, use the device's recovery method (U-Boot/TFTP or serial) **[unverified per device]**.
- **Node reachable only at `192.168.2.19`:** it never found a parent. Check backhaul cables, then `batctl o`.
- **Dry-run complains:** stop. Do not force.
- **Whole mesh down:** flash the hub from a laptop on its `lan1`; it works standalone without any other node.

## 7. After the migration
Publish signed firmware (README, "Signing firmware" and "Publishing a firmware release") so later updates run from the monitor tab.
Release images come from `setupnodebuild.sh --publish` builds made with `make EXTRA_IMAGE_NAME=release` (placeholders kept, radios off by default), never from the local images you flashed by hand.
Updates keep each node's own config; a node that is on a build older than the versioned releases is treated as version 0 and upgrades once.
Test the first release on ONE non-hub node (`script/updatefirmware.sh` on that node) before using the monitor-tab button, which updates every node at once.
After it reboots, `cat /etc/haasmesh/version` must print the new release version; running the updater again must answer "No new firmware".
