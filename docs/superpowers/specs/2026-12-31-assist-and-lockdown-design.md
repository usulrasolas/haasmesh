# Assist, Watch and Lockdown: unified design

**Status: SUPERSEDED by [docs/LOCKDOWN.md](../../LOCKDOWN.md), which is what was built.** Kept as the record of the first design.

Earlier status: under revision. An [independent review](2026-12-31-lockdown-independent-review.md)
found that its central claim (section 6) does not hold with the stated prerequisites, and proposes a simpler design. A decision
by the owner is open (password login on the nodes). Nothing here is built.

Original status: DESIGN. It replaces the earlier text in `docs/ROADMAP.md` and folds in every change from the
[red-team analysis](2026-12-31-lockdown-red-team.md) (R1 to R10, referenced below). Items marked **[to verify]** depend on
software behaviour not yet tested on a router.

## 1. Purpose

Let an AI assistant on the owner's PC help diagnose the network, and let the owner take command of every node away from a
gateway they no longer trust. Three modes, each a superset of the one before in reach and in caution:

| Mode | Who starts it | Reach | Changes anything? | Needs the R4S? |
|---|---|---|---|---|
| **Assist** | Owner, on the R4S's page | The R4S answers a fixed list of questions | No | Yes |
| **Watch** | Owner, on the R4S's page | The R4S relays the same questions to every node; all units log at a short interval | No | Yes |
| **Lockdown** ("Locking Down The Gibson") | Owner, from the PC, with a signature | Every node the message reaches | Yes: it removes everyone but the owner from command of the nodes | **No** |

Rules common to all three: nothing listens when no session is open; every session ends by itself; the assistant can ask only
named questions; every request and answer is logged.

Non-goals: keeping the network up against a hostile device on a backhaul cable; protecting internet traffic from a hostile
gateway; surviving a compromised owner PC. The analysis shows none of these can be had by design (its section 5 and 6).

## 2. Keys and who trusts what

| Key | Secret half lives | Public half lives | Can do | Lifetime |
|---|---|---|---|---|
| Firmware key | Offline (never on a daily machine) | Every image | Sign firmware and script releases; the only way to install a new lockdown key (R8) | Years |
| Lockdown key | Owner's PC, passphrase, ideally a USB stick kept unplugged | Every image, in a place no fixed-list command can write (R10) | Sign `restrict` and `grant` messages | Until rotated |
| Owner SSH key | Owner's PC | Every node | Root on every node | Until rotated |
| Management key | The R4S | Every node, **with a forced command** (prerequisite P1) | A fixed list of commands on nodes | Until rotated by signed update |
| Session key | Made by the PC per session | The R4S (Assist, Watch) or each node (Lockdown), with a forced command | The fixed list of questions | Minutes |
| Decoy key | The R4S, named to look valuable | Every node, forced command = raise the alarm | Nothing | Forever |

Trust order: firmware key > lockdown key > session key. The R4S holds no secret that can start, extend or end a lockdown.

## 3. Prerequisites (second wave, built first)

- **P1.** The management key is limited on every node to a fixed list of commands (SSH forced command), none of which writes
  outside its own data. Without this the R4S can prepare the nodes in advance and nothing below can be trusted (finding F2).
- **P2.** The monitor page on a node runs a fixed list of actions, not free command text (today `haas_mesh_tab.lua` `webcmd`
  passes any text to a root shell).
- **P3.** Central log and alerts (second wave, group 1): the tripwires in section 8 need somewhere to report.
- **P4.** WireGuard (group 2), if Assist is ever to be used from outside the house.

## 4. Assist and Watch (R4S present and trusted)

1. The owner presses "Open assist session" on the R4S's page, pastes the session public key the PC shows, and picks a period
   (default 30 minutes; Watch 15).
2. The R4S adds that key to its SSH server with a forced command (`assist.sh`) and no forwarding or terminal. A timer and the
   next boot remove it. The wrapper also refuses after the deadline.
3. The PC's MCP server connects by SSH and sends a question name. `assist.sh` looks the name up in a fixed table and runs the
   one command behind it. Unknown names are refused. Answers are size-limited and logged.
4. **Watch** adds: the R4S sends each node a random token with a period, over the management connection. A node holding a live
   token answers relayed questions and logs clients, links and logins at a short interval; it counts the period itself and
   stops on its own. A unit that cannot be reached is listed, never blocks. Each node's page shows "WATCH until hh:mm".

Questions at the start (all read-only): connected devices per unit and band with signal; address leases; devices not seen
before; mesh links and quality; open connections and top talkers on the gateway; firewall drops; logins and failed logins;
log tail; **integrity** (each script on the node checked against the signed scripts manifest, section 8).

Second tier, later: actions such as "block this device". Each is confirmed by the owner on a screen the assistant does not
control, showing the exact action. The assistant has no tool that changes anything.

Text chosen by other devices (host names, network names, log lines) reaches the assistant only as escaped data.
Default answers are counts and unknown devices; household detail only on request, because transcripts go to a cloud model.

## 5. Lockdown (R4S hostile, or gone)

### 5.1 What a node does when locked
Let `Priv(n)` be who can command node `n`. Lockdown reduces it to the owner's key alone. A `restrict` message makes the node:

1. stop accepting the management key;
2. switch off password login in the SSH server (R2);
3. stop its web server (R2), so the shared root password opens nothing;
4. end SSH sessions that are already open, except the one delivering the message **[to verify: how, with this SSH server]**;
5. blink its LED in the lockdown pattern (section 8);
6. if `hold=1`, refuse Wi-Fi devices it has not seen in the last 30 days (weak: see 5.5).

Every one of these only removes access. That is what makes replay harmless (5.3).

### 5.2 Messages
Plain text, fixed line order, checked against a strict pattern before anything else, at most 512 bytes, signed with `usign`.

```
haasmesh-lockdown-v1
kind=restrict
counter=<digits, at most 18>
period=<seconds, 60 to 3600>
hold=<0 or 1>
by=<a-z 0-9 and "-", at most 16>
```

```
haasmesh-lockdown-v1
kind=grant
challenge=<64 hex digits the node just issued>
grant=<session | release | keepout>
period=<seconds, 60 to 3600>
sessionkey=<one public key line, only with grant=session>
```

The first line is a fixed tag so a lockdown signature can never be mistaken for another kind.

### 5.3 The two kinds, and why (R1)
- **`restrict`** only shrinks `Priv(n)`. If every message accepted without a fresh challenge only shrinks `Priv`, then no
  replay or reordering can add anyone to it (each step maps `Priv` to a subset; a subset of a subset is a subset). So
  `restrict` may travel by any route, including from node to node, and an old copy can cause at most one more locked period.
  A node accepts one only if its counter is higher than the last accepted: this limits nuisance, it is not what safety rests on.
- **`grant`** adds something: the assistant's session key, an early end (`release`), or keeping the R4S out after the period
  (`keepout`). The node issues 32 random bytes over the SSH connection the owner opened; the PC signs them with the grant; the
  node accepts once, within 60 seconds. A recording is useless because the next challenge differs. No clock is involved.

### 5.4 Time (R4)
The period is counted on the kernel's monotonic clock, never the date, because nodes get the date through the R4S. The accepted
message is stored on flash; after a reboot the node re-applies it and counts the **whole** period again. A node refuses any
period above 3600 seconds. A newer `restrict` restarts the period. Ending early needs `grant=release` at each node.

### 5.5 Delivery
- **Direct:** the PC sends `restrict` to each node over SSH with the owner's key.
- **Node to node:** each locked node also publishes the signed message to its neighbours through alfred, which already runs on
  every node. Input from alfred is hostile (R7): fixed size and pattern; drop copies already seen (by hash) and any whose
  counter is not above the current one **before** verifying; verify at most 6 per minute. **[to verify: alfred's size limit and
  how fast data spreads]**
- **The PC's path (R5):** a wired port on the rack switch reaches the nodes only through the R4S (`br-lan` on the R4S joins
  `eth1.10` and `bat0`). So the PC connects to a node: that node's Wi-Fi, or a cable into a client port of an RT3200, with
  the fixed address 192.168.2.100/24. The nodes' SSH identities are saved on the PC beforehand; a changed identity ends the
  attempt, and no "new key" prompt is ever accepted during an incident.
- **Hold (R9):** shown in the tool as "hold unfamiliar devices (weak)". It works by hardware address, which can be copied from
  the air, so it stops a neighbour's phone and not an attacker. It never applies to the port or radio the PC is using.

### 5.6 The PC tool
One script in this repository (`pc/haaslock`, POSIX shell, run under WSL or Linux), so the procedure is not typed from memory:

| Command | Does |
|---|---|
| `prepare` | Makes the lockdown key, saves every node's SSH identity, checks the PC can reach each node directly, prints the card (section 8). |
| `lock [--hold] [--period N]` | Signs a `restrict` with the next counter, delivers it, prints which nodes obeyed and which did not answer. |
| `status` | Asks each node: locked or not, time left, who sent it. |
| `assist` | Makes a session key and sends `grant=session` to each node, for the MCP server. |
| `release` / `keepout` | The other two grants, node by node. |
| `rekey-wifi` | Changes both Wi-Fi keys from the PC (R6): stages the new keys on every reachable node, then all apply at the same moment on their own countdown. Nodes that missed it need a visit. |
| `drill` | The whole procedure with `period=60`, to be run once a year with the R4S unplugged. |

### 5.7 The incident procedure (physical first)
1. **Unplug the R4S's LAN cable.** Only this removes a hostile gateway from the mesh. Internet and address leases stop.
2. Connect the PC to a node (5.5).
3. `haaslock lock`. Read the list of nodes that obeyed. Walk round if needed: a locked node blinks.
4. `haaslock assist`, and look. Decide.
5. Replace the R4S's SD card with the clone, or re-flash it. `haaslock rekey-wifi`. Change the root password.
6. `haaslock release`, or let it expire.

## 6. What is claimed, and what is not

Claimed, given P1 and P2: after `lock`, and until the period ends, every node the message reached obeys only the owner's key,
whatever the R4S does. The four lemmas and their proofs are in the analysis, section 3.

Not claimed: that the network stays up; that internet traffic is protected from the gateway; that a node altered before P1
existed is honest; that the Wi-Fi keys are still secret; that any of this survives theft of the owner's PC.

## 7. Recovery paths
| Lost or stolen | Recovery |
|---|---|
| Lockdown key | A new one in a signed scripts or firmware release; this also resets the counter (R8). |
| Owner locked out during `keepout` | Serial console, or re-flash. `restrict` alone always expires. |
| Owner SSH key | The root password at a node's own cable while not locked; then replace the key by signed release. |
| Firmware key | No recovery short of re-flashing every unit by hand. Keep two offline copies. |

## 8. Black magic (small, cheap, worth more than their size)

- **Decoy key.** A never-used private key on the R4S with a tempting name. Every node authorises its public half with a forced
  command that only raises the alarm. One use means the R4S has been read. No false alarms by construction.
- **Lights as proof.** A locked node blinks a fixed pattern (`script/flashlednode.sh` already drives the LED). A web page can
  be faked from the network; a lamp in the barn cannot be made to blink, or stopped, from there.
- **Decoy network name.** One indoor unit carries a hidden second network that none of your devices is told about. Any attempt
  to join is not yours. Cost: a little airtime on one radio.
- **Tripwires.** A node reports the first use of the management key after a lockdown ends, any login by password, and any
  change to its own key files.
- **Integrity question.** A node checks each of its scripts against the checksum list of the signed scripts release it
  installed (`scripts.sha256sums`, which already exists). A node that was thoroughly taken over can lie; a hurried change
  shows up.
- **The card.** `haaslock prepare` prints one page: the procedure in 5.7, the fixed address, each node's address and SSH
  identity fingerprint. Kept at the rack, on paper, because in an incident the documentation is on the other side of the
  gateway you just unplugged.
- **The drill.** Once a year, R4S unplugged, sixty seconds. A procedure that has never been run does not exist.
- **Deliberately absent: automatic lockdown.** A node that locks on suspicion hands every intruder a switch that takes the
  network down. Detection alerts; only the owner's signature restricts.

## 9. Build order and tests

1. P3 (log, alerts), then P1 and P2 (fixed command lists). Tests: every existing hub-to-node operation still works through the
   list; anything not on the list is refused; a hostile argument cannot escape it.
2. Assist on the R4S. Tests: unknown question refused; deadline enforced with the clock set wrong; key gone after reboot; a
   hostile device name arrives escaped.
3. Watch. Tests: a node stops by itself when the R4S never says stop; an unreachable node is listed.
4. Lockdown node side. Tests, one per claim: forged signature refused; old counter refused; replayed `restrict` grants
   nothing; replayed `grant` refused; period counted with the date moved backwards and forwards; reboot restarts the period;
   period above the maximum refused; password and web login closed while locked and restored after; 1000 forged gossip
   messages cost at most 6 verifications a minute.
5. `pc/haaslock`, the decoy key, the LED pattern, the card.
6. A drill on the bench with the R4S unplugged, before it is ever needed.

## 10. Open items
- How to end SSH sessions already open when a node locks (5.1 step 4).
- alfred as the carrier: size limit and spread time (5.5).
- Whether the SSH server in OpenWrt 25.12 supports hardware security keys, which would stop the owner's SSH key being copied.
- Whether the SSH server honours every restriction wanted on a forced-command key (no forwarding, no terminal).
- Where the lockdown key and state live so that a script update cannot overwrite them and a sysupgrade keeps them.
