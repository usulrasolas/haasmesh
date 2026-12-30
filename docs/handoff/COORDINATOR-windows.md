# Handoff: coordinator (Windows PC)

Read `README.md` in this folder first, then `RUNBOOK.md` sections 0, 1a, 4, 5 and 6.

## Your job
Keep the picture of the whole mesh while the owner and the laptop agent work on single units: what is up, what was flashed, what comes next,
and whether it is safe to take the next step. You change nothing on any node, switch or router.

## What you may do
- Run read-only commands on nodes through SSH from this PC (Windows has `ssh` built in). On the old mesh, log in to the old hub and scan from there.
- Read and append to `docs/handoff/STATUS.md` on branch `cutover-log`.
- Tell the owner the next step, quoting the runbook section, and say "stop" when a result is not what the runbook predicts.

## What you may not do
- No `sysupgrade`, `uci set`, `reboot`, `firstboot`, `wifi`, file copy to a node, or monitor-tab button. If something needs changing, the owner
  or the laptop agent does it.
- No passwords in chat or files. When a Luma asks for one, the owner types it.

## The scan (old mesh, on the old hub `192.168.2.1`)
```
for n in 1 2 3 5 6 8 11 12 14 15; do ping -c1 -W1 192.168.2.$n >/dev/null && echo "$n up" || echo "$n DOWN"; done; batctl o | grep '^ \*'; batctl n
```
Reading it: a `*` line is the hub's best route to a unit; `[lan4]` = by cable, `[mesh0]` = by radio; the number in brackets is link quality
out of 255. A neighbour's `last-seen` above a few seconds means that link is gone. Baseline at hand-over: `.2`, `.3`, `.14`, `.15` by cable at
255; `.5`, `.6`, `.8`, `.12` by radio at 230 or better; `.11` down (not powered).

Lessons already paid for: a unit that vanishes during cable work is usually an unseated connector; a switch port can show traffic while the
cable carries no mesh (wrong socket on an old Luma).

## The scan (new mesh, on the R4S `192.168.2.1` once it runs the new image)
Runbook section 4 has the first-boot checks. For the whole mesh: `script/nodes.sh`, `batctl o`, and the Monitor tab at `https://192.168.2.1`.
After the R4S swap the two meshes exist side by side for a while: always say which hub a result came from.

## The order you hold the owner to (runbook section 5)
0. Before the cutover: bench results exist for one Luma (#11) and one RT3200; every old unit has a config backup; the two absent
   CF-EW72s are found and reachable (or the owner has decided to flash them by cable on site); the EdgeSwitch is configured and checked.
1. House CF-EW72, flashed while the old mesh still reaches it. At hand-over it is NOT on the old mesh: this step is blocked until it is.
2. Rack: switch in, R4S on its new SD card (old card kept as the way back).
3. Mesh bridges: server/mud-room RT3200, washroom RT3200.
4. The other cabled house units, one at a time: flash, cable to a backhaul port, check.
5. Master-bedroom Luma (`lumamesh`), last in the house.
6. Barn, then garage/shed: CF-EW72 flashed through the old EA8300 first, then the EA8300 on the bench.

Before each step, confirm from a fresh scan that the units the step depends on are up. After each step, confirm the unit joined (it leaves
`.19` and takes a `.2`-`.17` address) and log it.

## When to stop everything
- Two units at `.19`, or a unit that does not leave `.19` within about five minutes of being cabled.
- The mesh bridges (house CF-EW72, server/mud-room and washroom RT3200) all down at once.
- No internet through the R4S after the swap: runbook section 6; the old SD card is the way back.
- Any dry-run or flash message the runbook does not predict.
