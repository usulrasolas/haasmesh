# Channel Plan Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give each device a radio role so the mesh and the 5 GHz clients stop sharing channel 149, with channels assigned automatically when a node joins.

**Architecture:** Roles are fixed per build name in the `wireless_<dev>` files. A new build name `rt3200mesh` reuses the RT3200's network and package config with a mesh-keeping wireless file. `setchannels.sh` assigns channels from the node number; a per-device file in the image names the 5 GHz radio that may be re-channelled.

**Tech Stack:** uci wireless configs, BusyBox `ash`, the existing `tests/` harness.

**Spec:** `docs/superpowers/specs/2026-12-30-channel-plan-design.md`

## Global Constraints
- Mesh radios: channel 149, 40 MHz, on `ew72`, `ea8300` (radio1, upper band) and `rt3200mesh`. Mesh ID, SAE and the other mesh options unchanged.
- No 5 GHz client AP on `ew72` or on the EA8300's radio1. EA8300 radio2: channel 36, VHT80, clients.
- `rt3200`, `luma`: no `mesh0`; 5 GHz clients at 40 MHz on 36, 44 or 157. 2.4 GHz: HT20 on every radio device.
- Channel from node number N: 2.4 GHz = element (N mod 3) of `1 6 11`; 5 GHz = element (N mod 3) of `36 44 157`.
- Section names `ap_2g_1`, `ap_5g_1`, `ap_5g_2`, `mesh0`, `radio0..2` keep their meaning; scripts must not error on a section a device lacks.
- `--publish rt3200mesh` is refused; `--publish rt3200` serves both.

## Review Focus
1. A node without `mesh0` receives the hub's "change mesh name/key" command: no uci error, nothing changed, exit 0.
2. `setchannels.sh` on a device with a fixed 5 GHz plan (ew72, ea8300, rt3200mesh): a 5 GHz argument is refused; 2.4 GHz still works.
3. `setchannels.sh` with an out-of-plan or malformed channel: refused, nothing written.
4. `lookforparent.sh` on EA8300: its lower radio (limited to 5170-5330 MHz) must never be given 157.
5. An `rt3200mesh` unit updated with the release image built for `rt3200`: keeps its mesh role (config kept).

---

### Task 1: Wireless roles and the `rt3200mesh` build name
**Files:** Modify `etc/config/wireless_{rt3200,luma,ew72,ea8300}`, `script/setupnodebuild.sh`. Create `etc/config/wireless_rt3200mesh`, `device/rt3200/etc/haasmesh/chanplan5`, `device/luma/etc/haasmesh/chanplan5` (content: `radio1`), `tests/test_channels.sh`. Move `dump` from `tests/test_uci_syntax.sh` into `tests/lib.sh`.

**Interfaces — Produces:** `setupnodebuild.sh`: build name `rt3200mesh` uses `network_rt3200`, `diffconfig_rt3200`, `wireless_rt3200mesh`, no `device/rt3200/` overlay. `/etc/haasmesh/chanplan5` in an image names the one 5 GHz radio `setchannels.sh` may re-channel.

- [ ] Failing tests: per file, the Global Constraints values (mesh radio channel/htmode, absence or presence of `mesh0`, `ap_5g_1`, `ap_5g_2`, HT20 on radio0, EA8300 radio2 at 36/VHT80); all mesh-carrying files agree on channel, width, mesh ID, encryption; build tests for `rt3200` (chanplan5, no mesh0), `rt3200mesh` (mesh0, no chanplan5, RT3200 profile in `.config`), refused `--publish rt3200mesh`.
- [ ] Implement; `sh tests/run.sh`; commit.

### Task 2: Channel assignment and scripts on nodes without a mesh radio
**Files:** Create `script/setchannels.sh`, `script/hasmesh.sh`. Modify `script/lookforparent.sh`, `setmeshssidpw.sh`, `getmeshname.sh`, `setapssidpw.sh`, `gobacktostatic.sh`, `splitwifi.sh`, tests.

**Interfaces — Produces:** `setchannels.sh auto <N> [--no-reload]`; `setchannels.sh <5ghz|-> <2.4ghz|-> [--no-reload]` (5 GHz one of 36 40 44 48 149 153 157 161 165, 2.4 GHz 1-11). `hasmesh.sh`: exit 0 when `wireless.mesh0` exists.

- [ ] Failing tests with stub `uci`: for every N from 2 to 17 the two channels match the constraint formula; devices without `chanplan5` get only the 2.4 GHz channel (Review Focus 2, 4); bad values refused with nothing written (3); the mesh name/key commands skip a node without `mesh0` locally and through the hub's remote guard (1); AP name commands use `uci -q set` so a missing section is silent; `lookforparent.sh` calls `setchannels.sh auto`.
- [ ] Implement; `sh tests/run.sh`; commit.

### Task 3: Documents
- [ ] README (build names, which image for which RT3200), RUNBOOK (3a-3d radio roles, section 4 `iw dev` checks and a room/channel table, rule 12 names the two mesh bridges, `setchannels.sh`), `docs/DEVICE-REPORT.md` (radio plan, per-device rows, images). Commit.

### Task 4: Build verification
- [ ] Real tree: `setupnodebuild.sh` for all six build names, local and `--publish` (rt3200mesh local only). ImageBuilder images for the five radio builds; R4S rebuilt from source. All wireless files parse with the image's own `uci` under emulation. Record sizes in the report.
