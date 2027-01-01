# Roadmap: first, second and third wave

Agreed 31 December 2026. The first wave moves today's features onto the new foundation and adds nothing. Every item below waits
until the cutover (RUNBOOK.md section 5) is finished, because nothing has run on the real hardware yet and each addition would be
one more unknown on the day. A group starts only when the gate of the one before it is passed.

Each group gets its own design document and tests before any of it is built. Nothing here is built yet, except the channel planner
prototype ([findings](superpowers/specs/2026-12-31-channel-planner-spike.md)).

## Before and during the cutover (checks, not features)
- R4S clock correct after boot, and IPv6 inbound refused: RUNBOOK.md section 4.

## Group 1: operations safety
| Item | Note |
|---|---|
| Nightly config backup of every node, pulled to the R4S | Turns a dead unit into a short swap. |
| A clone of the R4S SD card | The gateway is a single point of failure on a wearable card. |
| One central log on the R4S, size-capped | For faults like an unexplained reboot. |
| Alerts: node down, link weak, internet down | Sent to a phone. |
| Self-recovery when a node loses the hub | Wi-Fi restart only, rate-limited. No automatic reboots. |

Gate: a restore from backup has been done once, on purpose.

## Group 2: gateway (R4S only)
| Item | Note |
|---|---|
| Encrypted DNS to the upstream resolver | Hides lookups from the provider. |
| All client DNS forced through the R4S | Otherwise devices with a built-in DNS address bypass it. |
| WireGuard and dynamic DNS for remote admin | The only way in from outside. |
| SQM (cake) on the WAN | Needs the measured line speed. |
| Optional: ad and malware blocking by DNS | Expect an occasional site to whitelist. |

Gate: remote login works from mobile data with only WireGuard open.

## Group 3: Wi-Fi (the only group that changes every radio unit)
| Item | Note |
|---|---|
| Guest network on its own VLAN, clients isolated | The largest security gain. |
| IoT network | Same mechanism as guest. |
| Management-frame protection, optional mode | After a test with the oldest client devices. |
| Roaming help (802.11k/v); 802.11r as a trial on two units | 802.11r is known to upset some clients. |
| Higher minimum 2.4 GHz rate | Test range in the barn first. |
| Channel planner as a button on the hub | Needs the hardware answers listed in its findings. |

Gate: a guest device reaches the internet and nothing else, and the CF-EW72 image still fits its flash.

## Group 4: hardening and streamlining
| Item | Note |
|---|---|
| Monitor tab: a fixed list of actions instead of free command text | |
| Monitor tab: send the session token and command in the request body, not the address | LuCI's legacy `XHR.post` appends them to the URL (`luci.js`, `Request.request`, case 'POST'). Encrypted in transit by HTTPS, but a password change then sits in a URL. |
| Mesh-management key replaceable by a signed update | Today it changes only by re-flashing every unit. |
| **First in this group:** the R4S's management key limited to a fixed list of commands on the nodes | Today it is a root shell on every node, so a compromised R4S owns the mesh. A prerequisite for Lockdown (design, section 3). |
| Backhaul switch ports locked to their unit's address | Wired mesh links have no password. |
| Unused upstream files removed | Less to audit. |
| Canary updates | |
| Later: WPA2/WPA3 mixed mode; the channel planner on a schedule | |

Gate: an independent review passes.

# Third wave: a new monitor page and map, on the R4S

Added 31 December 2026 at the owner's request: replace the whole inherited monitor page, including its "super-cool network map".
It comes last because it draws on the central log, alerts and backups from group 1. Until then the hardened old page stays, because
the first wave depends on its buttons (Wi-Fi change, firmware and script updates).

What is wrong with the old page:
- Units are bare IP addresses in text order (.12 before .2), with no room, device type or role.
- A red or green dot per unit and nothing else: no link quality, no reason, no history beyond a count of failed pings.
- Six "Run" boxes that print raw command output; results vanish on reload.

What is wrong with the old map:
- Every cabled unit is a mesh neighbour of every other through the switch, so n cabled units draw n(n-1) arrows (two per pair).
  The house alone has 7 cabled units: 42 arrows that say only "these are on the same switch".
- Units are IP addresses and client devices are hardware addresses, with no rooms and no names.
- It shows this instant only: no history, no health.
- Every node carries the drawing code, including the CF-EW72 with the least flash.

| Item | Note |
|---|---|
| One map served by the R4S | Units by room. The switch is one hub with a spoke per cabled unit: n lines instead of n(n-1). |
| Cable and radio links told apart, quality shown | Radio links are the ones worth watching: the outbuildings and the fallback mesh. |
| Clients as a count per unit and band | Names on request, not on the map. |
| History over days | Link quality, node up and down, internet up and down. |
| Health per node | Firmware version, last backup, clock, uptime, load average (shown against the unit's core count), free memory. |
| Tests and actions as named buttons | Speed test, path trace, updates, Wi-Fi change: a fixed list (group 4), results kept with their time. |
| Nodes only report | The old page and map code are removed from the nodes. |

## Assist, Watch and Lockdown (an AI helper on demand; taking command back from a gateway you no longer trust)

Requested 31 December 2026. **The design is one document: [assist-and-lockdown-design](superpowers/specs/2026-12-31-assist-and-lockdown-design.md)**,
written after a [red-team analysis](superpowers/specs/2026-12-31-lockdown-red-team.md) of the first draft. Nothing is built.
**An [independent review](superpowers/specs/2026-12-31-lockdown-independent-review.md) then found the design's central claim false
as written and proposed a simpler one. The table below is the intent, not the mechanism.**

**Built since:** the simpler design, described in [LOCKDOWN.md](LOCKDOWN.md): lock from the PC with the owner's key, a recovery key,
a read-only watch key and a time-limited assistant server. Bench drill still to do.

| Mode | Started by | Reach | Needs the R4S |
|---|---|---|---|
| Assist | Owner, on the R4S's page | The R4S answers a fixed list of read-only questions for a limited time | Yes |
| Watch | Owner, on the R4S's page | The same, relayed to every node, with all units logging at a short interval | Yes |
| Lockdown ("Locking Down The Gibson") | Owner, from the PC, with a signature | Every node obeys only the owner's key until the period ends | No |

Nothing listens when no session is open; every session ends by itself; the assistant can ask only named questions.
Lockdown is built last, needs the fixed command lists of group 4 first, and starts with a physical step: unplug the R4S.

Looked at and not used: `morninglight-el/openwrt-mcp-server` (read 31 December 2026): an always-running service with one fixed
token over unencrypted HTTP, an MQTT broker, and a compiled program in every image. The opposite of on-demand and time-limited.

Default, open to change: a page in the R4S's own web interface behind its login, reachable from outside only over WireGuard.

Gate: the old page is gone from every node. The feature set is then locked.

## Decisions changed
- **Key-only SSH on nodes: now adopted** (31 December 2026), with an offline recovery key so a lost key is not a reset of every unit. Built; see [LOCKDOWN.md](LOCKDOWN.md).
- **One root password per node: proposed**, derived on the owner's PC from one offline master secret, with only the hash on each node. Not built.

## Decided against
| Item | Why |
|---|---|
| DNSSEC validation, for now | It fails closed when the clock is wrong, and the R4S has no clock battery. |
| Automatic reboots | They turn one fault into a loop. |
| Radar-shared 5 GHz channels | A unit must leave the channel on radar, dropping its clients. |
| Each node choosing its own channel | Uncoordinated; the hub decides. |
