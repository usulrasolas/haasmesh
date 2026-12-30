# Channel plan: stop the mesh and the clients sharing one channel

Status: approved, built and merged. This is the design record as approved; where later work changed a detail (a second mesh variant `lumamesh`, the washroom mesh unit, the security hardening after the audits), RUNBOOK.md and docs/DEVICE-REPORT.md are the current reference.
Tags: **[owner]** = decided by the owner. **[call]** = design choice, open to correction. **[verify]** = only hardware can confirm.

## Why
Today every radio node runs the mesh link and its 5 GHz client access point on one radio, so all of them sit on channel 149 and share its
airtime. The house is where the traffic is **[owner]**, and its nodes have wired backhaul, so they do not need the mesh radio role.

## Decisions
- House nodes run wired, with both radios for clients **[owner]**.
- One RT3200 keeps the Wi-Fi mesh fallback: the one in the server and mud room, which also holds the rack and the R4S **[owner]**.
- The EA8300s keep meshing, on one of their two 5 GHz radios **[owner]**. Hardware allows only the upper-band radio on channel 149.
- The three CF-EW72s have reasonable line of sight to each other **[owner]**; they carry the house-to-outbuilding links.

- Added after the merge **[owner]**: the house has three or four Lumas. Two or three are cabled; the one in the master bedroom is not. It gets a
  `lumamesh` build (same hardware, mesh + clients on channel 149), the same way as `rt3200mesh`. With four or five cabled house units and
  three clean 5 GHz client channels, some cabled units share a channel.

## Approaches considered
| | Approach | Result |
|---|---|---|
| 1 | Keep everything on channel 149 | Rejected: the problem itself |
| 2 | All wired nodes drop the mesh role | Rejected by the owner for the EA8300s and one RT3200, which keep it |
| **3** | **Role per device, one RT3200 as second mesh landing point** | **Chosen** |
| 4 | Cable or fiber to the outbuildings | Later; only garage to shed has conduit |

## The plan
| Device | 5 GHz | 2.4 GHz |
|---|---|---|
| CF-EW72 x3 (house, barn, garage/shed) | Mesh only, channel 149, 40 MHz. No 5 GHz clients. | Clients, 20 MHz |
| EA8300 x2 (barn, garage/shed) | Upper radio: mesh only, channel 149, 40 MHz. Lower radio: clients, channel 36, 80 MHz (fixed; today it is automatic and can land on a radar channel). | Clients, 20 MHz |
| RT3200 x2 and the Luma (house, wired) | Clients only, 40 MHz, own channel: 36, 44 or 157 | Clients, 20 MHz |
| RT3200 "mesh" (server and mud room) | Mesh + clients on channel 149, 40 MHz, as today but narrower | Clients, 20 MHz |

Channel arithmetic (US, no radar-detection channels): the upper block 149-161 splits into two 40 MHz halves, 149+153 (centre 5755 MHz) for the
mesh and 157+161 (centre 5795 MHz) for one access point. The lower block gives 36+40 (5190 MHz) and 44+48 (5230 MHz). That is three clean 40 MHz
client channels for the three clean house access points, with the mesh on a fourth. All mesh radios use the same width, since peers must agree.

2.4 GHz: 20 MHz everywhere, channels 1, 6, 11. Only three exist, so with five house radios some neighbours share; the assignment spreads them.

### How a node gets its channels **[call]**
Images stay identical per model. When a node joins and takes its number N (`192.168.2.N`), `lookforparent.sh` sets:
- 2.4 GHz channel = the (N mod 3)-th of 1, 6, 11, on every radio node;
- 5 GHz client channel = the (N mod 3)-th of 36, 44, 157, on the wired-AP devices only.
`script/setchannels.sh <5 GHz> <2.4 GHz>` overrides it on a node, for when two neighbours end up on the same channel. The runbook gets a table to
note each node's room and channels.

### The one RT3200 that keeps the mesh **[call]**
A second build name, `rt3200mesh`: same hardware, same packages, same network config, but the wireless config with `mesh0` (channel 149, 40 MHz, shared
with its 5 GHz clients). Flash that image onto the server/mud-room unit; flash `rt3200` onto the others. Updates keep each unit's wireless config,
so the role survives. Release images exist once per board: `--publish rt3200mesh` is refused, `--publish rt3200` serves both.

## What changes for the owner
- 5 GHz clients in the house stop competing with the mesh (except near the server/mud-room unit).
- The house-to-outbuilding links are 40 MHz. Their wired side is 100 Mbit/s, so little is lost, and 40 MHz reaches further than 80.
- CF-EW72s serve clients on 2.4 GHz only.
- A wired house node whose cable fails is offline until the cable is fixed (no Wi-Fi fallback), except the server/mud-room unit.
- The Wi-Fi mesh reaches the wired side through the house CF-EW72 and the server/mud-room RT3200. If both are down, the outbuildings lose the house.
- Scripts that change the mesh name or key skip nodes without a mesh radio, quietly.

## Acceptance checks
Before hardware: wireless files parse with the real `uci`; unit tests for the channel assignment (every N from 2 to 17), for `setchannels.sh`, for
`rt3200mesh` builds and its refused `--publish`; all images rebuilt.
On the bench **[verify]**: `iw dev` shows the planned channel and width on every radio; `iw dev mesh0 station dump` on a CF-EW72 lists its peers at
40 MHz; an EA8300 with its cable pulled still reaches the hub over its own mesh radio; `iperf3` from a 5 GHz client on a clean house node.

## Out of scope
Radar-detection (DFS) channels, WPA3 for clients, band steering, transmit-power tuning, cabling to the outbuildings.
