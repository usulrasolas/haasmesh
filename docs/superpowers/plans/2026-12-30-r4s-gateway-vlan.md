# R4S Gateway, LAN/Backhaul VLANs and Dependency Bumps Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add the NanoPi R4S as the wired, fixed-hub gateway image, document the VLAN switch setup and cutover, and apply the pre-deploy dependency changes.

**Architecture:** The R4S is a fifth build device with no radio. `setupnodebuild.sh` learns a "wired hub" device class and a per-device overlay directory; a first-boot script on the R4S pins MACs, hub DHCP and a service firewall zone. Radio-assuming scripts learn to skip cleanly. Switches are configured by hand from the runbook.

**Tech Stack:** POSIX/BusyBox `ash` scripts, OpenWrt 25.12.7 (uci, netifd, batman-adv), shell tests with stub commands, headless Chromium for the map page.

**Spec:** `docs/superpowers/specs/2026-12-30-r4s-gateway-vlan-design.md`

## Global Constraints
- OpenWrt stays at `v25.12.7`. LuCI feed pin: `1d5ca2b3b30b378cb4147f9c0cb4d827e5bf7473`.
- R4S: target `rockchip/armv8`, profile `friendlyarm_nanopi-r4s`, board name `friendlyarm,nanopi-r4s`.
- The unit is the 1 GB DDR3 model: the R4S image carries `buildpatch/r4s/package/boot/uboot-rockchip/patches/110-nanopi-r4s-1gb-ddr3.patch` (copied into the tree by `setupnodebuild.sh r4s`) and must be built from source.
- VLAN 10 = LAN (`eth1.10`, MTU 1500), VLAN 20 = backhaul (`eth1.20`, MTU 1560), untagged `eth1` = service `192.168.3.1/24`, `eth1` MTU 1560, `eth0` = WAN.
- Hub values: `192.168.2.1/24`, DHCP start 20, limit 230, leasetime 12h, hostname `MaxwellMesh_1`.
- Nothing device-specific goes under `etc/` (it is copied onto every live node by `setupnode.sh`).
- Scripts must run under BusyBox `ash`; no bashisms in new code. Never commit secrets.
- A radio device with a missing `wireless_<dev>` file must still fail the build.

## Review Focus
1. First-boot script re-runs after an update that keeps config: MACs must not change and no second firewall zone may appear.
2. `/etc/board.json` has no MAC (SD card ID unreadable): the script must write no empty `macaddr`.
3. A release holds both `friendlyarm_nanopi-r4s` and `friendlyarm_nanopi-r4s-enterprise` images: each board picks only its own.
4. `--publish r4s`: must succeed with no placeholders and no radios, and still print the release naming instruction.
5. Hub-wide Wi-Fi commands (`setapssidpw.sh`, `setmeshssidpw.sh`) reach the R4S over ssh: no uci errors, exit 0.

---

### Task 1: Test harness and build script device classes
**Files:** Create `tests/run.sh`, `tests/lib.sh`, `tests/test_setupnodebuild.sh`, `tests/fixtures/dhcp.conf`. Modify `script/setupnodebuild.sh`, `etc/config/diffconfig_common`. Create `etc/config/diffconfig_r4s`, `device/r4s/.keep`.

**Interfaces — Produces:**
- `tests/run.sh` runs every `tests/test_*.sh` with `busybox ash` when present, else `sh`; exit 1 on any failure.
- `tests/lib.sh`: `ok <msg>`, `fail <msg>`, `mkstub <dir> <name> <body>` (writes an executable stub and prepends `<dir>` to `PATH`), `fake_tree` (temp OpenWrt-like dir with `haasmesh` symlink, `package/network/services/dnsmasq/files/dhcp.conf`, and a stub `make` that leaves `.config` as written).
- `setupnodebuild.sh`: `COMMON_DEVICES="rt3200 luma ea8300 ew72 r4s"`, `WIRED_HUB_DEVICES="r4s"`. For a wired hub: no secrets file needed, no `wireless` file written, no `dhcp.lan.ignore`, and `haasmesh/device/<dev>/` is copied over `files/` last (for every device, when the directory exists).
- `setupnodebuild.sh`: `LUCI_PIN` constant; when `feeds/luci/.git` exists and its `HEAD` differs, die unless `HAASMESH_SKIP_LUCI_PIN=1`.

- [ ] Write failing tests: (a) `r4s` local build with no secrets file succeeds, `files/etc/config/wireless` absent, `files/etc/config/dhcp` has no `option ignore`; (b) `--publish r4s` succeeds (Review Focus 4); (c) `rt3200` without secrets file dies; (d) a radio device whose `wireless_` file is removed dies; (e) `device/r4s/` content lands in `files/`, and not for `rt3200`; (f) no `diffconfig_*` contains `luci-app-commands`; (g) wrong LuCI pin dies, right pin passes.
- [ ] Run `sh tests/run.sh`; expect failures.
- [ ] Implement; `diffconfig_r4s` = the three `CONFIG_TARGET_rockchip*` lines for `friendlyarm_nanopi-r4s`. Remove `CONFIG_PACKAGE_luci-app-commands=y` from `diffconfig_common`.
- [ ] Run tests; expect pass. Commit.

### Task 2: R4S network config and first-boot script
**Files:** Create `etc/config/network_r4s`, `device/r4s/etc/uci-defaults/90-haasmesh-r4s`, `tests/test_r4s_defaults.sh`, `tests/test_uci_syntax.sh`.

**Interfaces — Produces:** named sections `network.eth1_dev` (`eth1`), `network.eth1_lan` (`eth1.10`), `network.eth1_bh` (`eth1.20`), `network.wan_dev` (`eth0`), interfaces `lan`, `bat0`, `bat_eth1`, `service`, `wan`, `wan6`; firewall zone section `firewall.haas_service`.

- [ ] Failing tests with stub `uci` (logs calls, answers `-q get` from a fixture) and stub `jsonfilter`: first run sets `wan_dev.macaddr`=WAN MAC, `eth1_dev.macaddr` and `eth1_lan.macaddr`=LAN MAC, `eth1_bh.macaddr`=`00:` + last five octets of the LAN MAC; sets the hub DHCP values, hostname, `luci.sauth.sessiontime=360000`, zone `haas_service` (input ACCEPT, output ACCEPT, forward REJECT, network `service`). Second run with those values present issues no `set` (Review Focus 1). Missing MAC in board.json: no `macaddr` set, exit 0 (Review Focus 2).
- [ ] `test_uci_syntax.sh`: every `etc/config/network_*` and `wireless_*` parses (only `config`/`option`/`list` lines, balanced quotes); `network_r4s` has the Global Constraints values and no `bat_mesh0`.
- [ ] Implement both files. `network_r4s` copies the `bat0` block from `network_rt3200` unchanged. MTU and MAC only in `config device` sections.
- [ ] Run tests; commit.

### Task 3: Scripts tolerate a node without a radio
**Files:** Create `script/hasradio.sh`, `tests/test_noradio.sh`. Modify `script/getapssid.sh`, `getmeshname.sh`, `setapssidpw.sh`, `setmeshssidpw.sh`, `splitwifi.sh`, `gobacktostatic.sh`, `lookforparent.sh`, `flashled.sh`.

**Interfaces — Produces:** `/root/script/hasradio.sh` exits 0 when `uci -q show wireless` lists a `wifi-device`, else 1.

- [ ] Failing tests with stub `uci`/`wifi`/`ssh`: without a radio, `getapssid.sh` and `getmeshname.sh` print `no radio` and exit 0; the "just a node" branch of `setapssidpw.sh`/`setmeshssidpw.sh` and `splitwifi.sh` issue no `uci set wireless.*` and exit 0 (Review Focus 5); the hub branch sends each node a command that begins with the `hasradio.sh` guard. With a radio, the issued commands are unchanged from today.
- [ ] `flashled.sh`: model `FriendlyElec NanoPi R4S` uses `/sys/class/leds/red:power` and leaves it on afterwards; an unknown model exits with a message instead of writing to `/trigger`. Test with a fake sysfs root via `HAASMESH_SYSROOT` (default empty).
- [ ] Implement; run tests; commit.

### Task 4: Signed updates cover the R4S
**Files:** Create `tests/test_release.sh`. Modify `script/signrelease.sh` / `script/updatefirmware.sh` only if a test fails.

- [ ] Tests with real `usign` (build from `https://github.com/openwrt/usign` into a temp dir if not installed) and stub `sysupgrade`: a release with `...-release-rockchip-armv8-friendlyarm_nanopi-r4s-squashfs-sysupgrade.img.gz`, the `-enterprise-` twin and one `linksys_e8450-ubi` image signs; board `friendlyarm,nanopi-r4s` selects exactly its own image, likewise the enterprise board (Review Focus 3); board `friendlyelec,nanopi-r4s` is refused with "no image for board".
- [ ] Run; fix scripts if needed; commit.

### Task 5: jQuery trim
**Files:** Replace `node_modules/jquery/` with only `dist/jquery.min.js` (3.8.0, from the npm tarball, sha512 checked against the registry) and `LICENSE.txt`. Create `tests/test_map_page.sh`, `tests/fixtures/mapdata.html`.

- [ ] Test: build `dotbat.html` as `makebatmap.sh` does (`dottop.html` + fixture with `txt`..`txt4` + `dotbottom.html`), load it in headless Chromium, assert no console errors and that `window.springy` exists. Skip with a visible `SKIP` line only when no Chromium is available.
- [ ] Run against 3.5.1 first (pass), swap, run again (pass). Check `setupnode.sh`/`setupnodebuild.sh` still copy the folder. Commit.

### Task 6: README and RUNBOOK
**Files:** Modify `README.md`, `RUNBOOK.md`.

- [ ] README: fifth device `r4s` in the device list, wired-layout table and build commands; LuCI pin step (`sed` on `feeds.conf.default` into `feeds.conf` before `feeds update`); `sh tests/run.sh`; `luci-app-commands` removed.
- [ ] RUNBOOK: new section "Rack switches" (EdgeSwitch reset, firmware, password, per-port MTU 9216, VLAN 10/20, PVID, ingress filter, PoE mode per port, management VLAN last, `write memory`; port map and wiring rules from the spec; TL-SG1024DE and TL-SG1016 notes); new section "NanoPi R4S" (check `free -m` first, write a new SD card with `gunzip -c ... | dd`, keep the old card, first-boot checks, modem power cycle); section 2 bench island led by the R4S; section 5 cutover order with the barn and garage/shed steps and the "never cable old to new" rule; section 4 gains the MTU, large-ping, isolation and `iperf3` checks. Fleet line and hub statements corrected (hub = R4S).
- [ ] Check every command in the new sections against the EdgeSwitch CLI reference text and the scripts. Commit.

### Task 6b: Presets (added after the owner asked for nodes to be as pre-programmed as possible)
**Files:** Modify `script/setupnodebuild.sh`, `script/lookforparent.sh`, `README.md`, `RUNBOOK.md`, `.gitignore`. Create `device/common/etc/uci-defaults/80-haasmesh-preset`, `script/apssid.sh`, `switch/edgeswitch-48.cli`, `tests/test_presets.sh`.

- [ ] Failing tests: every preset lands in a local image as the spec's table says, with modes 600 for hash and keys and no plain password anywhere; the hub alone gets the private key; `--publish` images carry none; bad values are refused; the first-boot script sets a missing root password, never replaces one, ignores a malformed hash, and keeps a chosen time zone; the switch file has MTU, ingress filtering and PoE as designed.
- [ ] Implement; run `sh tests/run.sh`; commit.

### Task 7: Build verification (no repo artifact)
- [ ] In a real `v25.12.7` tree with feeds at the pins: `setupnodebuild.sh` for all five devices, local and `--publish`; expect "OK: .config ... has every requested option" ten times.
- [ ] ImageBuilder 25.12.7 for all five targets with the `files/` overlay and the package list from the diffconfigs: images build; record sizes against each flash limit; in the R4S root filesystem confirm `eth0`/`eth1`, `red:power`, `kmod-r8169`, the uci-defaults file and no `/etc/config/wireless`.
- [ ] Report: passed, or blocked with the named cause. Push; update the PR description.
