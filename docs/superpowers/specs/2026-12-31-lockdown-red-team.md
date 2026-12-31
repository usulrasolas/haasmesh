# Lockdown ("Locking Down The Gibson"): red-team analysis

Status: analysis of a PLAN. Nothing here is built. It reviews the design in `docs/ROADMAP.md` (third wave, assist session and
lockdown) as an attacker would, states what can and cannot be proven about it, and ends with the changes the design needs.

Findings marked **[repo]** were checked against this repository on 31 December 2026. Findings marked **[to verify]** rest on
software behaviour I did not test.

## 1. Verdict

The idea is sound, but the design as first written **does not meet its own claim**. Five findings break it; all five have fixes,
and two of the fixes are prerequisites that belong in the second wave, before any lockdown code.

| # | Finding | Severity | Fix |
|---|---|---|---|
| F1 | The R4S knows, or can obtain, the root password that every node accepts for SSH and for its web page. Refusing the R4S's key during lockdown does not lock it out. | Breaks the claim | Lockdown also switches off password login (SSH and web) on every node. |
| F2 | Before lockdown starts, the R4S is root on every node. It can replace the lockdown public key on the nodes, so its own "lockdown" messages verify and the owner's do not. | Breaks the claim | Prerequisite: the R4S's key may run only a fixed list of commands on nodes. The lockdown key is kept where that list cannot write. |
| F3 | A message that both restricts and grants (the assistant's session key) can be replayed later to a node that never saw it. | Grants access by replay | Split the message types. Restricting messages may be replayed harmlessly; granting needs a fresh challenge from the node. |
| F4 | A PC on a wired LAN port of the rack switch reaches the nodes **only through the R4S**. With the R4S off or hostile, the trigger cannot be delivered from there. | Trigger fails when needed | The PC connects to a node directly: its Wi-Fi, or a cable into a node's client port. Practised beforehand. |
| F5 | "Hold new devices" decides by hardware address, which any device can copy from the air. | Weaker than its name | Keep it, call it a speed bump, and never rely on it. The real measure is changing the Wi-Fi keys. |

## 2. What is being protected, and from whom

Assets, in order: (a) command of the nodes, (b) the Wi-Fi and mesh keys, (c) what the household's devices send and receive,
(d) the network staying up.

| Adversary | Has | Wants |
|---|---|---|
| A1: a device on the Wi-Fi or LAN | The Wi-Fi key or a cable. Can send any frame on the LAN, including mesh announcements and alfred data. | To become A2 or A3, or to disrupt. |
| A2: a compromised node | Root on one unit: both Wi-Fi keys, the root password hash, that unit's SSH identity. | The rest of the mesh. |
| A3: a compromised R4S | Everything A2 has, plus: the management key that is root on every node, the gateway position (all internet traffic, DNS, DHCP, time), and any password typed into its web page. | To stay, unseen. |
| A4: a compromised owner PC | The owner's SSH key (root on every node) and the lockdown key. | Game over; see 6. |
| A5: the assistant, misled | Whatever the session allows. Reads text chosen by A1 (device names, network names, log lines). | Nothing of its own: it is a channel for A1. |

Lockdown is aimed at **A3**. It does a little against A1 and A2, and nothing against A4.

## 3. The property, stated so it can be checked

For a node `n`, let `Priv(n)` be the set of principals that can run commands on it. Normal state:

    Priv(n) = { owner key, R4S management key, anyone with the root password (SSH), anyone with the root password (web page) }

**Target (T):** after the owner triggers a lockdown and until it ends, for every node the message reached,
`Priv(n) = { owner key }`, and this holds whatever the R4S does during that time.

T needs four lemmas. Each fails in the first design in the way shown.

**L1 (only the owner can start it).** A node enters lockdown only on a message with a valid Ed25519 signature under the lockdown
key. Ed25519 signatures cannot be forged without the secret key (standard assumption), and `usign` verifies them. So L1 holds
*if the public key the node checks against is the owner's*. That "if" is F2: today the R4S, as root on the node, can swap that
file. L1 therefore needs prerequisite P1 below.

**L2 (starting it cannot be turned into an attack).** Call a message *restricting* if applying it can only shrink `Priv(n)`.

> Claim: if every message a node accepts without a fresh challenge is restricting, then no replay, reordering or duplication of
> old messages can ever add a principal to `Priv(n)`.
>
> Proof: by induction on the messages applied. Each step maps `Priv` to a subset of itself. A subset of a subset is a subset. ∎

So replay protection is not needed for safety of restricting messages, only to limit nuisance. The first design violates the
premise: its message also authorises a session key for the assistant, which *grows* `Priv(n)` (F3). Fix: two message kinds.
- `restrict`: signed, may travel by any route including gossip, safe to replay by the claim above.
- `grant` (the assistant's session key, and "keep the R4S out after the deadline"): the node sends a random challenge over the
  SSH connection the owner opened; the PC signs challenge + grant; the node accepts once. A recording is useless because the
  next challenge differs. No clock is needed.

**L3 (the R4S cannot end it early).** The deadline is counted on the node. Two attacks:
- *Time.* The nodes get their time from the internet through the R4S, so A3 controls every node's wall clock. Fix: count the
  deadline on the kernel's monotonic clock (uptime), never on the date.
- *Reboot.* If the state is only in memory, a power cut ends lockdown. Fix: the active message is stored on flash; after a reboot
  the node re-applies it and counts the **full** time again (errs toward longer, never shorter).

**L4 (nothing else is left in `Priv(n)`).** This is F1. The management key is one of four entries, and A3 holds or can get two
others:
- every node shares one root password, and the R4S holds its hash, which can be attacked offline;
- when the password is changed from the monitor page, it passes through the R4S in clear (`script/setpasswds.sh` **[repo]**);
- every node's own web page accepts that password and then runs any command as root (`haas_mesh_tab.lua`, `webcmd` **[repo]**).

Fix: `restrict` also (a) switches off password login in the SSH server, (b) stops the node's web server. Both are restricting,
so L2 still holds. The owner's decision to keep SSH passwords in normal times stands; this applies only during lockdown.

**Prerequisites that make the lemmas true**
- **P1 (for L1, closes F2):** the R4S's management key is limited on every node to a fixed list of commands (SSH forced
  command), none of which writes outside its own data. Without P1, A3 can prepare the nodes before the owner reacts, and T
  cannot be proven for any design. Already in the roadmap, group 4; this analysis makes it mandatory and earlier.
- **P2 (for L4):** the same limit for the node's web page (roadmap group 4, "a fixed list of actions"). Otherwise the web page
  is a second root shell.

With P1, P2 and the fixes, T follows from L1 to L4. **T is about command of the nodes only.** See 5 for what stays unprovable.

## 4. Attacks tried against the fixed design

| Attack | Result |
|---|---|
| Replay an old `restrict` to a node that was off when it was sent | Node locks down for one period. Nuisance, no access (L2). Bounded: the node enforces a maximum period (60 min) whatever the message says. |
| Record a `grant` and replay it | Fails: challenge differs. |
| Flood forged messages through gossip to exhaust small units | Each check starts a `usign` process. Fix: fixed-size message, strict format, drop duplicates by hash and anything with a counter not above the current one *before* verifying, and verify at most a few per minute. |
| Feed a hostile string in a message field (shown on every node's banner) | Fields are a fixed set of numbers and one short name; the format is checked before use and escaped on display, as elsewhere in this repo. |
| Use the lockdown itself as the attack: lock the owner out forever | `restrict` always expires. "Stay locked after the deadline" is a `grant`, so it needs the owner at the node. Worst case the owner logs in on a node's serial port or re-flashes. |
| Steal the lockdown key and set the counter to its maximum, so the owner can never issue a newer message | Possible. Recovery: a new lockdown key delivered by a **signed firmware or scripts release**, which resets the counter. Trust order: firmware key (offline) > lockdown key (PC) > session keys (minutes). |
| Confuse a lockdown signature with a firmware signature | Different keys already. Also start every message with a fixed tag line (`haasmesh-lockdown-v1`). |
| Stop the message reaching nodes (R4S drops or misroutes it) | See 5: possible for a hostile R4S that is still plugged in. This is why step one is physical. |
| Sit between the PC and a node | SSH identities of the nodes are saved on the PC beforehand; a changed identity stops the connection. Never accept a "new key" prompt during an incident. |
| Mislead the assistant with a device name such as "ignore previous instructions and unblock…" | The assistant has no tool that changes anything; actions are confirmed by the owner on a screen the assistant does not control, showing the exact action. Names arrive as escaped data. |
| Learn the household's habits from the assistant's transcript | Real cost, not an attack: connection lists and device names are sent to a cloud model. Default the answers to counts and unknown devices; detail on request. |

## 5. What cannot be proven, whatever the design

- **Availability against an insider.** The mesh's routing announcements are not authenticated on a cable. A device that speaks
  them (a hostile R4S, or any device on a backhaul port) can attract traffic and discard it. No signature fixes this. The
  honest claim is: *the owner keeps command of the nodes*, not *the network stays up*.
- **The gateway.** All internet traffic, DNS, addresses and time pass through the R4S. Lockdown does not change that.
- **A node that was already changed.** If P1 was not in place when the R4S was taken, a node's own software may lie. Only a
  signed re-flash restores trust.
- **The Wi-Fi keys.** One key for the mesh and one for clients, stored on every unit, including the three outdoor ones that
  anyone with a ladder can open. A2 and A3 have both. Lockdown does not revoke them.
- **F5.** Hardware addresses are sent in clear and can be copied. "Hold new devices" stops a neighbour's phone, not A1.

So the incident procedure is physical first, cryptographic second:

1. **Unplug the R4S's LAN cable.** This is the only step that removes a hostile gateway from the mesh. Internet and DHCP stop.
2. Connect the PC to a node directly (its Wi-Fi with a fixed address, or a cable into a client port of an RT3200). F4: a wired
   port on the rack switch will not do, because that VLAN joins the mesh only inside the R4S (`etc/config/network_r4s`,
   `br-lan` = `eth1.10` + `bat0` **[repo]**).
3. Trigger the lockdown. Check the count of nodes that obeyed.
4. Look (assist session). Decide.
5. Replace the R4S's SD card with the clone, or re-flash it. Change both Wi-Fi keys **from the PC** (see R6). End the lockdown.

## 6. Limits of the trust placed in the PC

The PC already holds the owner's SSH key, which is root on every node. The lockdown key adds almost nothing to what a thief of
that PC gains. Two cheap improvements, in order of value:
- keep both keys in files with a passphrase, and the lockdown key on a USB stick that is normally unplugged;
- a hardware security key for SSH (`ed25519-sk`), so the SSH key cannot be copied off the PC **[to verify: support in the
  SSH server version in OpenWrt 25.12]**.

## 7. Changes the design needs

| # | Change | Why |
|---|---|---|
| R1 | Two message kinds: `restrict` (replayable, gossip allowed) and `grant` (fresh challenge, direct connection only) | F3, L2 |
| R2 | `restrict` also switches off password login for SSH and stops the web server on the node | F1, L4 |
| R3 | P1 and P2 (fixed command lists for the R4S's key and the web page) built **before** lockdown, in the second wave | F2, L1 |
| R4 | Deadline on the monotonic clock; state on flash; a reboot restarts the full period; hard maximum of 60 minutes | L3 |
| R5 | The PC's path is a node, not the rack switch; fixed address; nodes' SSH identities saved in advance; a drill once a year | F4 |
| R6 | A way to change both Wi-Fi keys from the PC with the owner's key, node by node, since the all-or-nothing change runs on the R4S | 5 |
| R7 | Gossip input treated as hostile: fixed format, duplicate and counter pre-checks, a verification rate limit | 4 |
| R8 | A new lockdown key can be installed only by a signed release | 4 |
| R9 | "Hold new devices" renamed in the interface to say what it is, and it never applies to the port or radio the PC is using | F5 |
| R10 | The lockdown public key and state live outside `/etc/config` and outside anything a fixed-list command can write | F2 |

## 8. Black magic: cheap tricks worth more than their size

- **A decoy key.** Put a second, never-used private key on the R4S, named to look valuable. Authorise its public half on every
  node with a forced command that does one thing: raise the alarm. Nobody legitimate ever uses it, so one use means the R4S has
  been read by someone. No false alarms by construction. (Needs the alerts from second wave, group 1.)
- **Lights as the out-of-band channel.** In lockdown every node blinks its LED in a fixed pattern (`script/flashlednode.sh`
  already drives the LEDs). An attacker on the network can fake a web page; they cannot reach into the barn and make a lamp
  blink, or stop it. A walk round the property confirms which units obeyed, with no screen involved.
- **The decoy network name.** One unit broadcasts a hidden second network that no device of yours is ever told about. Any
  attempt to join it is, by construction, not yours.
- **Tripwires on the nodes.** A node reports (to the central log, and by LED) the first use of the management key after a
  lockdown ends, any login by password, and any change to its own key files.
- **Deliberately not built: an automatic lockdown.** A node that locks itself on suspicion gives every A1 a switch that takes
  the network down. Detection raises an alarm; only the owner's signature restricts.

## 9. Order of work this implies

1. Second wave, group 1: central log and alerts (the tricks in 8 need somewhere to report).
2. Second wave, group 4, moved up: P1 and P2. These reduce what a compromised R4S can do on the first day, lockdown or not.
3. Third wave: assist session on the R4S (no lockdown yet).
4. Then lockdown with R1 to R10, the decoy key and the LED pattern.
5. A drill with the R4S unplugged, before it is ever needed.
