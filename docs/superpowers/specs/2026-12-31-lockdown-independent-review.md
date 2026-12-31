# Assist, Watch and Lockdown: independent review

An independent reviewer read the [unified design](2026-12-31-assist-and-lockdown-design.md) and the repository on 31 December
2026, forming its findings before opening the [first red-team analysis](2026-12-31-lockdown-red-team.md). This is the record of
what it found. Its key factual claims were spot-checked afterwards and hold. **The design is not to be built as written.**

## Verdict
With only the stated prerequisites P1 and P2, the design's central claim is **false**. Two reasons:

1. **The lock comes too late.** In normal times every node accepts one shared root password for SSH and for its web interface.
   A compromised R4S sees that password in clear whenever it is used or changed on the hub's page. It can log in to each node
   before any lockdown and plant a key or a job.
2. **The lock removes named entries instead of allowing only the owner.** It takes away the management key, the password and
   the web server, but never says "every key except the owner's". Whatever was planted beforehand survives it.

A narrower claim is provable: *a node that was clean when locked, enforcing an owner-only allowlist from early boot, with
deadlines merged by maximum*. That needs more prerequisites, and once they exist most of the signed-message machinery is unnecessary.

## What the first analysis and the design got wrong
| Claim | Correction | Evidence |
|---|---|---|
| "Restricting messages only shrink access, so replay is harmless" | True of the set at one instant, false of the period: "a newer restrict restarts the period" lets a later message with a shorter period end a lock early, and `hold=0` lifts `hold=1`. Merge by maximum and OR instead. | design 5.4 |
| "An old copy causes at most one more locked period" | The counter is lost when a node is re-flashed or reset; every old message can then be replayed in order. | `keep.d/ssh` keeps four paths, not the state |
| Node-to-node spread through alfred | alfred runs with only the hub as master; without the R4S there is very likely no spread at all. | `script/alfredinfo.sh:14-20` |
| P1: "every existing hub-to-node operation still works" through a list that "writes nothing outside its own data" | Today's operations include a root password change, appending keys, copying files anywhere, factory reset and free-form settings. The list has to be cut, not preserved. | `script/setpasswds.sh`, `script/cptoeachnode.sh`, `script/hubpush.sh` |
| P2 closes the web path | It fixes one tab. A root login to the stock web interface is still root. | `etc/config/diffconfig_common` |
| The integrity check uses a checksum list that "already exists" | That list covers two files (the archive and its version) and is deleted after install. | `script/signscripts.sh:26`, `script/updatehaasmesh.sh` |
| Lights "cannot be made to blink from the network" | The hub blinks any node's LED today. An indicator, not proof. | `monitor_tab.htm`, `script/flashlednode.sh` |
| Decoy key: "no false alarms by construction" | False alarms if it sits where the SSH client tries keys by default; and the alarm must not go to the R4S. | reasoned |
| Hidden decoy network | A hidden network with no clients never reveals its name, so nobody can try to join it. Drop it. | reasoned |
| Lockdown key "with a passphrase" | `usign` keys have no passphrase option as far as known. | to verify |
| Fixed PC address 192.168.2.100 | Inside the address pool (.20 to .249). | `device/r4s/etc/uci-defaults/90-haasmesh-r4s:26-27` |
| Restore the R4S from its cloned SD card | The clone holds the same management key the attacker has. Rotate that key first. | `script/setupnodebuild.sh` |

## What it found that nobody had raised
- Planned nightly backups to the R4S would hand it every node's SSH identity, defeating the saved-identity check. The central
  log and the alarms would also sit on the suspect machine.
- Settings staged on a node before the lock, and delayed jobs, survive it: a staged mesh change would be committed by the
  owner's own Wi-Fi rekey and cut off the outbuildings.
- The lock must be in force before the network starts at boot; this repository starts its own services 60 seconds after boot.
- A reboot loop makes a lock permanent. A one-hour maximum lapses while the owner is walking to the barn.
- The reset button on an outdoor unit (5 seconds) wipes lock state; failsafe boot gives root.
- `iperf3 -s` runs as root on every node from boot (`etc/rc.local:23`).
- The owner's key is optional in the build (`SSH_PUBKEY`); a node without it would lock with nobody able to log in.
- If the assistant has a terminal on the PC, it can use the owner's SSH key directly. The design must state that it has none.
- The challenge-response grant is sound but redundant: it is only ever issued over an owner SSH session, which is already root.

## The simpler design it proposes
1. **Permanent hardening (does most of the work):** the management key limited to a minimal fixed list; password login off on
   nodes for SSH; the web interface off the nodes; `iperf3 -s` removed; the management key replaceable from the PC over the
   owner's SSH. Recovery from a lost owner key is the reset button.
2. **Lockdown becomes one command:** the PC logs in to each node with the owner's key and runs "owner keys only until
   uptime + N, merged by maximum, enforced at boot". No lockdown key, no signed messages, no counter, no gossip, no hold.

What is lost: locking a node the PC cannot reach by SSH. Gossip would not have reached it either without the R4S.

**Step 1 reverses an earlier decision of the owner (SSH password login stays on). It is the owner's call.**

## Changes required before building, in order
1. Close password login on nodes in normal times (SSH and web), or drop the central claim.
2. Define the lock as an allowlist of owner keys, enforced before networking at every boot.
3. Cut the management key's command list: no password change, key append, file copy, factory reset, free-form settings.
4. Merge deadlines by maximum; a later message never shortens a lock.
5. Replace gossip, grant, hold and the lockdown key with one command over the owner's SSH, or build a carrier that works without the R4S.
6. Never send node identities, backups or alarms to the R4S.
7. Rotate the management key from the PC during an incident, before release and before the clone goes in.
8. On lock: end all other sessions and delayed jobs, and discard staged settings.
9. Keep lock state across firmware updates; fail closed if it cannot be written; treat a factory-reset node as lost.
10. Make the Wi-Fi rekey all-or-none with roll-back, and state that it needs every node clean.
11. Deny port forwarding on every restricted key, and test it.
12. Move the PC's address out of the pool; prove owner-key login to every node in `prepare`.
13. Remove `iperf3 -s` from nodes.
14. State that the assistant has no terminal or key access on the PC.
15. Tricks: decoy key off the default path with its alarm to the PC or phone; lights as an indicator only; drop the hidden
    network; build a real per-file signed manifest.

## Where both reviews agree
The five findings of the first analysis are real. Unplug the R4S first. No automatic lockdown. Count time on the monotonic
clock. Anything that grants must not be replayable. Availability cannot be proven. The PC is the root of trust.
