# Cutover handoffs

Two agents help with the migration of the mesh to OpenWrt 25.12.7. Each starts from its own file:

| Agent | Machine | File | May change things on the mesh? |
|---|---|---|---|
| Coordinator | Windows PC (on the house LAN) | `COORDINATOR-windows.md` | No. It watches, checks and decides the order. |
| Build and flash companion | Linux laptop | `BUILD-FLASH-laptop.md` | Yes, one unit at a time, each flash confirmed by the owner. |

`RUNBOOK.md` in the repository root is the authority. Where a handoff and the runbook disagree, the runbook wins and the agent says so.

## Shared facts (state on 2026-12-30)

**Old mesh, all healthy at hand-over.** SSID `WRTNRS`, mesh on 5 GHz channel 149, gateway = the R4S on FriendlyWrt at `192.168.2.251`
(its WAN side has a public address straight from the modem).

| Old address | Unit | Firmware | Link to old hub | Image it will get |
|---|---|---|---|---|
| `.1` (old hub) | RT3200 | snapshot r17341 (2021) | it is the hub | `rt3200` or `rt3200mesh` by room |
| `.2` | RT3200 | snapshot r17341 | cable | `rt3200` or `rt3200mesh` by room |
| `.3` | RT3200 | snapshot r17341 | cable | `rt3200` or `rt3200mesh` by room |
| `.5` | EA8300 (outbuilding) | 19.07.4 | radio | `ea8300`, two-stage migration (runbook 3b) |
| `.8` | CF-EW72 (same outbuilding) | snapshot | radio, cabled to `.5` | `ew72` |
| `.12` | Luma, master bedroom, no cable | snapshot r14933 (2020) | radio | `lumamesh` |
| `.14` | Luma, cabled (mesh socket = `eth0`) | snapshot r14933 | cable | `luma` |
| `.15` | Luma, cabled (mesh socket = `eth1`) | snapshot r14933 | cable | `luma` |
| none | mesh radio `32:23:03:80:d3:05`, base MAC `00:23:03:80:d3:01` | unknown | radio | unidentified; probably the house CF-EW72 |
| (off) | Luma "#11", for the centre of the house, cabled | unknown | not powered | `luma`; the first bench unit |
| (off) | second EA8300 + CF-EW72 (other outbuilding) | unknown | not powered | `ea8300`, `ew72`; free bench units |

Which RT3200 is in which room is NOT recorded: the owner must say which of `.1`/`.2`/`.3` are the server/mud-room and washroom units
(both get `rt3200mesh`); the third gets `rt3200`.

**Logins.** The RT3200s, `.5` and `.8` accept the old hub's SSH key. The Lumas refuse it but accept their own root password. Old units need
the legacy SSH options of runbook 1a (`$OLD`). Passwords are typed by the owner; an agent never asks for one in chat and never writes one to a file.

**Not yet verified on hardware (stop and report on the first unit of each):**
- RT3200: r17341 predates the 24.10 flash-layout change, so the dry run should refuse and the bootloader installer step of runbook 3a applies. Never `-F` an RT3200.
- Luma: no compat version, so the dry run should answer "Image version mismatch ... force required"; runbook 3c lists the checks before `-F -n`.
- EA8300 two-stage migration and socket mapping; CF-EW72 PoE type (label not read yet: 802.3af/at or 24 V passive) and its `eth0` jack;
  the EdgeSwitch configuration; the 1 GB R4S booting the new image; the mixed-vendor mesh at 40 MHz.

**Open items for the owner:** identify the unnamed unit (label with `00:23:03:80:d3:01`); PoE label of the house CF-EW72; which RT3200 is in which room.

## Rules for both agents
1. One unit at a time. A fresh node comes up as `192.168.2.19`; two at once collide.
2. Identify before flashing (`cat /tmp/sysinfo/board_name`), dry-run before flashing (`sysupgrade -T -n`), and read the answer.
3. A reflashed node cannot rejoin the old mesh. Nothing in service is flashed before the owner says the cutover has started.
4. Never cable an old-firmware node to a new one or to a backhaul switch port.
5. Local images, `~/.haasmesh-secrets`, `~/.haasmesh-meshkey` and `firmware.sec` hold keys: never upload, commit, paste or send them anywhere.
   Never reuse an old Wi-Fi key.
6. No merge, release upload or push to `master` without the owner asking for exactly that.
7. If a message is not the one the runbook predicts, stop and show it to the owner. Do not improvise with `-F`.

## Talking to each other
The agents are on different machines and do not share a session. They share `docs/handoff/STATUS.md` on the git branch `cutover-log`:
pull, append one dated line per event (unit, action, result), push. No secrets, no passwords, no image files in it. If git is not at hand,
the owner carries the message.
