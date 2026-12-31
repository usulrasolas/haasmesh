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
| Mesh-management key replaceable by a signed update | Today it changes only by re-flashing every unit. |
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

## Assist session (an AI helper, on demand only)

Requested 31 December 2026: let an AI assistant on the owner's PC help diagnose the network, but only when asked for, for a limited
time, and never as a service that is always listening.

| Rule | How |
|---|---|
| Nothing listens when no session is open | No new daemon and no new port. The session rides on SSH to the R4S, which is already there. |
| Opened by the owner, per session | A button on the new monitor page (or one command on the R4S) creates a one-session key and shows it once. |
| Time limit | Default 30 minutes. The R4S removes the key at the deadline and at reboot; the wrapper also refuses after the deadline. |
| Fixed list of questions, read-only by default | The key can only run one wrapper script (SSH forced command). It accepts named diagnostics, never free command text. |
| Changes need a second, separate yes | Actions (block a device, restart a radio) are a second tier, each confirmed by the owner on the page. |
| Everything is recorded | Each request and its answer go to the central log (group 1). |
| Reach | LAN only, or over WireGuard (group 2). Never from the internet side. |

Read-only diagnostics to start with: who is connected (per unit, per band, with signal), DHCP leases, devices never seen before,
mesh links and quality, open connections and top talkers on the gateway, firewall drops, recent logins and failed logins, logs.

The MCP server itself runs on the owner's PC next to the assistant and talks SSH to the R4S; the routers carry only the wrapper script.
Names that devices choose for themselves (host names, network names) are passed as data and escaped, as on the map: they must never
be able to instruct the assistant.

### Follow-up that finishes wave 3: "Locking Down The Gibson" (the session rippled to every node)

The owner's name for it. In scripts and logs the short name is `lockdown`.

Requested 31 December 2026. One trigger on the R4S extends an assist session to the whole mesh, for the case where something looks
wrong and every unit should be watched at once.

| Rule | How |
|---|---|
| One trigger, hub outward | The R4S issues a session token (random, with a time to live) and sends it to every node over the management SSH it already has. |
| The assistant still has one door | It talks only to the R4S. The R4S relays the fixed-list questions to the nodes and merges the answers. No node opens anything new. |
| Each node keeps its own deadline | A node counts the time to live from when it received the token (no reliance on clocks agreeing) and stops answering after it, even if the R4S never says "close". |
| Not all-or-nothing | Unlike a Wi-Fi change, a unit that cannot be reached must not block the rest: the answer lists which units did not report. |
| What it adds while active | A snapshot of every unit at the start (clients, links, logins) to compare against; then client lists, links and logins from every unit at a short interval, into the central log. |
| Visible | Every node's page shows "LOCKING DOWN THE GIBSON until hh:mm" and who opened it. One session at a time. |
| Closing | "Close now" on the R4S ripples out the same way; the deadline closes it anyway. Shorter default than a normal session (15 minutes), renewable by the owner only. |
| Read-only by itself | It widens where the questions go, not what may be done. Actions stay in the second tier, one confirmation each. |
| The one action that fits the name | "Hold new devices": for the length of the session, devices never seen before get no address and no way out. Off unless the owner ticks it when opening the session. |

Built last, after the single-R4S assist session has been used for real.

Looked at and not used: `morninglight-el/openwrt-mcp-server` (read 31 December 2026). It is an always-running service on the router
with one fixed token over unencrypted HTTP, it needs an MQTT broker, two of its five commands restart the network, and it would add
a compiled program to every image. That is the opposite of on-demand and time-limited.

Default, open to change: a page in the R4S's own web interface behind its login, reachable from outside only over WireGuard.

Gate: the old page is gone from every node. The feature set is then locked.

## Decided against
| Item | Why |
|---|---|
| DNSSEC validation, for now | It fails closed when the clock is wrong, and the R4S has no clock battery. |
| Key-only SSH, or one root password per node | A lost key or list means a reset on every unit. Owner's decision. |
| Automatic reboots | They turn one fault into a loop. |
| Radar-shared 5 GHz channels | A unit must leave the channel on radar, dropping its clients. |
| Each node choosing its own channel | Uncoordinated; the hub decides. |
