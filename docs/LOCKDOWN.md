# Locking Down The Gibson: battle stations for the mesh

One command from your PC closes every node to everything except your own keys, for a set time. A second, read-only key lets
an assistant of your choice read logs and state while you work, for a time you set. Built 31 December 2026 from the
[independent review](superpowers/specs/2026-12-31-lockdown-independent-review.md) of the earlier design.

**Status:** code and tests are in the repository (`sh tests/run.sh`). Not yet run on real hardware: do the drill below on
the bench before relying on it.

## Who the opponent is
- Someone on your Wi-Fi who has the client password (friends from the hackerspace included). Physical access is out of scope.
- The internet side: constant scanning of your public address.
- A compromised R4S, which today holds a key that is root on every node.

## What is always on (normal times)
| Measure | Where | Effect |
|---|---|---|
| Keys only for SSH | every node built with `SSH_PUBKEY` | a guessed or overheard root password no longer opens a node's shell |
| No test server | every node | `iperf3 -s` no longer runs as root from boot; the speed test starts a one-shot server |
| Internet side silent and logged | R4S | unasked-for traffic is dropped without an answer; drops are logged, at most 10 a minute |
| Larger log buffer | R4S | 1 MB, so there is something to look back at |
| Lock re-applied at boot | every unit | a stored lock is in force before the network comes up |

The R4S keeps password login in normal times (your earlier choice; it is your way in from any device).

**Still open, in order of value** (not built): the node web interface still takes the root password, so a compromised R4S or
a Wi-Fi client who learns it is root on that node through the browser; and the R4S's key is still an unrestricted root key
(the "fixed command list" in the roadmap's group 4). Until both are closed, lockdown stops new access but cannot undo access
taken earlier.

## Keys
| Key | Kept | Can do |
|---|---|---|
| Owner key | your PC, with a passphrase | everything |
| Recovery key | **offline**: a USB stick in a drawer, never on the PC | everything. The way back in if the owner key is lost or the PC dies |
| Watch key | your PC, `~/.haasmesh/watch_key`, no passphrase | fixed read-only reports (`script/watch.sh`). No shell, no forwarding, no changes |
| Hub key | the R4S | manage the nodes in normal times. **Stops working while locked** |

Make them once, on the PC (Windows PowerShell, macOS or Linux; `ssh-keygen` ships with all three):

```bash
ssh-keygen -t ed25519 -C owner -f ~/.ssh/id_ed25519
```
```bash
ssh-keygen -t ed25519 -C recovery -f recovery_key
```
```bash
ssh-keygen -t ed25519 -C watch -N "" -f ~/.haasmesh/watch_key
```

Move `recovery_key` (the private half) to the USB stick and delete it from the PC. Put the three **public** lines in
`~/.haasmesh-secrets` on the build laptop as `SSH_PUBKEY`, `RECOVERY_PUBKEY` and `WATCH_PUBKEY`, then build and flash as usual.
List the units in `~/.haasmesh/nodes`, one address per line, `192.168.2.1` first.

## Commands (on the PC)
| Command | What it does |
|---|---|
| `python pc/haaslock.py prepare` | learns and pins each unit's SSH identity; shows which can be locked. Run once, on a day you trust the network |
| `python pc/haaslock.py drill` | a 60-second lock, to prove it works |
| `python pc/haaslock.py lock 3600` | **battle stations** for an hour (60 to 86400 seconds) |
| `python pc/haaslock.py status` | OPEN or LOCKED, with time left, per unit |
| `python pc/haaslock.py release` | open again now |
| `python pc/haaslock.py hubkey-remove` | take the R4S's key off every node for good |
| `python pc/haaslock.py hubkey-set new.pub` | give every node a new R4S key |
| `python pc/haaslock.py report` | save status, logins, firewall log and file checksums of every unit to a file |
| `python pc/haaslock.py assist 30` | let the assistant read for 30 minutes (at most 240); `assist stop` ends it |

## What "locked" means, and why it holds
While a unit is locked, its list of accepted keys is **rebuilt** from the owner list (owner + recovery) plus the read-only
watch key. Password login is off, the web server is stopped, other open sessions are ended, staged settings are discarded.

1. **Allowlist.** The accepted set is written from the owner list; it is not the old list minus some entries. A key planted
   before the lock is not in the owner list, so it is not in the result.
2. **Never shortened.** A new lock sets the period to max(requested, time left). Let *d* be the deadline on the uptime clock;
   every lock sets *d* := max(*d*, now + period), so *d* never decreases. Only `release`, which needs an owner key, lowers it.
3. **Clock.** Time is counted on uptime, which the network cannot set. The date comes through the gateway and is not used.
4. **Reboot.** The lock is stored on flash and re-applied at boot, before the network, for its **whole** period. A reboot can
   lengthen a lock, never shorten it. Your keys work throughout, so a long lock costs you one `release`.
5. **Unlock is derived.** Opening rebuilds the list from the owner list and the stored hub key. Nothing saved earlier is
   restored, so a planted key does not come back.
6. **No lock-out.** A unit with no owner key refuses to lock.

**What it does not claim:** it cannot clean a node that was already taken over as root before the lock (root can rewrite the
owner list). It does not stop Wi-Fi traffic, and it does not keep the internet up. If you suspect the R4S itself, **unplug it
first**; the mesh keeps running without internet, and your PC reaches the nodes directly.

## Battle stations, step by step
1. If the R4S is the suspect: pull its power. Otherwise leave it.
2. `python pc/haaslock.py lock 3600`. Any unit reported NOT LOCKED is to be treated as open.
3. `python pc/haaslock.py assist 60` and start your assistant with the server below. Ask it who is on the network.
4. `python pc/haaslock.py report` keeps a copy of the evidence on the PC.
5. If the R4S was compromised: `hubkey-remove`, rebuild the R4S with a **new** management key, `hubkey-set`.
6. Change the Wi-Fi password from a node you trust, then `release`.

## The assistant (MCP server)
`pc/haaslock.py mcp` is a local server for Claude Desktop, Claude Code or any MCP client. It is not a network service: the
app starts it, it talks over standard input and output, and it ends with the app.

```json
{ "mcpServers": { "haaslock": { "command": "python", "args": ["C:/path/to/haasmesh/pc/haaslock.py", "mcp"] } } }
```

| Tool | Gives |
|---|---|
| `session_info` | minutes left, the node list, the reports available |
| `node_report` | one report from one node |
| `all_nodes_report` | the same report from every node, to compare |

Reports: `status`, `log`, `fwlog` (firewall drops), `auth` (logins and failed passwords), `mesh`, `clients`, `conns`,
`listen`, `procs`, `keys`, `changes`, `files` (checksums).

Limits, each enforced in code and tested:
- **Time.** Every call checks a deadline only you set. No session, or an expired one, means every call is refused.
- **Read-only twice over.** The server has no tool that changes anything, and it uses only the watch key, which each node
  ties to `script/watch.sh`. Even a client that ignores the server gets reports and nothing else.
- **Fixed inputs.** Node addresses must be in your list; report names come from a fixed set; line counts are 1 to 2000.
- **Audit.** Every call is appended to `~/.haasmesh/audit.log`.
- **Hostile text.** Logs can contain text an attacker wrote (a host name, a Wi-Fi name). Each result is labelled as untrusted
  data. Treat the assistant's conclusions as advice and run the commands yourself.

An assistant with a terminal on the PC (Claude Code) could also use your owner key if it is unlocked in an agent. Keep the
owner key behind its passphrase, or use a chat client with no terminal during an incident.

## Built-in reactions: recommended, not built
There is deliberately **no automatic lockdown**: anything on the network that can trip it gives your friends a button that
locks you out of your own web pages. Alarms are automatic; the lock is your decision.

| # | Idea | Stops or shows | Recommendation |
|---|---|---|---|
| 1 | Node management (SSH, web) reachable only from the R4S and your PC's address | a Wi-Fi client attacking the nodes directly | **Do first.** Largest gain against people on your Wi-Fi |
| 2 | Separate Wi-Fi name and network for visitors, internet only | friends on the main network at all | **Do**, after migration as already planned |
| 3 | Management frame protection required, WPA3 where clients allow | forced disconnects and handshake capture | **Do**; check older clients first |
| 4 | Canary ports on the R4S (telnet, a fake admin page) that nothing legitimate touches | someone scanning from inside: one touch is a certain alarm | **Do.** Cheap and no false alarms |
| 5 | Notice on a new device joining, and on a failed SSH or web login | new arrivals and password guessing | **Do**, as a line on the monitor page and in `auth` |
| 6 | Evil-twin watch: nodes look for your Wi-Fi name on a radio that is not yours | a fake access point collecting your password | **Do**; nodes already scan for the channel plan |
| 7 | Rate limit on SSH and web logins | password guessing | **Do** on the R4S; nodes take keys only |
| 8 | Decoy key on the PC, valid nowhere, that alarms when tried | a stolen PC key store | Later. Alarm must go to the PC or phone, not the R4S |
| 9 | Encrypted DNS upstream with a blocklist, queries to bad names logged | malware phoning home, DNS snooping by the ISP | **Do** in the gateway group |
| 10 | Nightly checksum compare across nodes (`files` report) | a node whose scripts were changed | **Do**; the report exists, the schedule does not |
| 11 | Block the internet side by country or reputation list | scanning noise | Skip. Dropping silently already costs them more than you |
