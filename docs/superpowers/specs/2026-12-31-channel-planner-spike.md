# Channel planner: proof of concept and findings

Status: PROTOTYPE on a branch. Nothing is wired to a button, a schedule or `setupnode.sh`. Nothing was run on a radio.
Decision so far (owner, 2026-12-31): button only, driven from the hub; a schedule only once it is proven.

## What was asked
Automate keeping neighbouring units off each other's channels. Today `setchannels.sh auto N` spreads units by node number (N mod 3),
which knows nothing about which units are actually near each other.

## What the prototype is
| File | Runs on | Does |
|---|---|---|
| `script/chanscan.sh` | a node | turns `iw dev <if> scan ap-force` into lines `<address> <MHz> <dBm>` |
| `script/chanplan.sh` | the hub | reads a report of who hears whom, prints which radios should move |
| `tests/test_chanplan.sh` | build machine | 28 checks, including a comparison with trying every possible plan |

Missing on purpose (the integration, not the idea): collecting the reports over SSH, mapping addresses to node radios, applying the
plan through `hubpush.sh`, the Monitor-tab button.

## The model, and why it is the right quantity
Each radio `i` gets a channel `c_i` from the allowed set (2.4 GHz: 1, 6, 11; 5 GHz clients: 36, 44, 157). Minimise

    cost = sum over pairs of our radios (i,j):  w_ij * ov(c_i, c_j)   +   sum over foreign networks f heard by i:  p_if * ov(c_i, c_f)

- `w_ij` and `p_if` are received powers in linear units (from dBm: -100 dBm = 1, every +10 dB = x10). Linear, because interfering
  powers add; decibels do not. A -50 dBm neighbour therefore outweighs a thousand -80 dBm ones, which is the physically right ranking.
  For a pair, the stronger of the two directions is used.
- `ov(a,b)` is how much two channels overlap, from 0 to 1. 5 GHz: 1 if both lie in the same 40 MHz block ((36,40), (44,48),
  (149,153), (157,161)), else 0. 2.4 GHz: 1, 0.7272, 0.2714, 0.0375, 0.0054, 0 for channels 0 to 5 or more apart. Those five numbers
  are the published overlap factors for the 22 MHz 802.11b mask, quoted from memory **[to check against the source before production]**;
  the plan only depends on their order, and for the channels we hand out (1, 6, 11) only on "5 apart = 0".
- Radios marked `fixed` are never moved: every radio that carries the mesh (channel 149), and the EA8300's lower 5 GHz radio.
  They still count as interferers for the others.

## Proof that the answer is the minimum
Claim: `chanplan.sh` returns an assignment of least cost.

1. The search enumerates free radios in a fixed order and, for each, every allowed channel: the leaves of that tree are exactly all
   `k^n` assignments (k channels, n free radios).
2. The cost of a partial assignment (the terms among radios already placed, plus their foreign terms) is a sum of non-negative
   numbers, and placing further radios only adds non-negative terms. So the partial cost is a lower bound for every leaf below it.
3. A branch is cut only when its partial cost already exceeds the best complete cost found so far. By 2, no leaf below it can be
   cheaper than that best. So no cheaper assignment is ever skipped.
4. Therefore the best leaf found is a global minimum. Among equal-cost plans the one that moves fewest radios is kept, and the current
   channel is tried first, so an already-optimal layout returns `NOCHANGE`.

Checked, not just argued: on 20 random 7-radio layouts (fixed radios and foreign networks included) the planner's cost equals an
independent try-everything calculation in the test. That comparison found a real bug in the first version (the fixed radios' foreign
terms were left out of the planned cost). A deliberately greedy variant (best channel per radio, no backtracking) is non-optimal on 8
of the same 20 layouts, so the test does tell the two apart.

Cost of the search: worst case `3^16`, about 43 million leaves, for 16 radios. In practice the bound cuts nearly all of it: fully
connected random layouts took 30-50 ms for 12 radios and 100-370 ms for 16 on the build machine, in BusyBox awk. A router is perhaps
20 to 50 times slower, so seconds, not minutes **[unmeasured on the R4S]**.

## Worked example (invented signal levels, your unit names)
Input: the four cabled client-only radios free; mud room and washroom fixed on 149; the garage EA8300's lower radio fixed on 36.
The living-room RT3200 and Luma `.14` both start on 36 and hear each other at -52 dBm; Luma `.15` and Luma #11 both start on 44
and hear each other at -55 dBm; a neighbour's network sits on 44 at -62 dBm near `.15`.

    SET living 157
    SET luma15 157
    COST 101128.600000 190.113000

Two radios move instead of four: the living-room unit and Luma `.15` share 157 because they barely hear each other (-78 dBm), which
separates both strong pairs and takes `.15` off the neighbour's channel. Co-channel power drops 532-fold (27 dB). With invented
inputs the numbers prove the arithmetic, not your house.

## What the source code proves about the scan
Read from the exact versions in the 25.12.7 build tree:

| Question | Finding | Where |
|---|---|---|
| Which scan tool is in the images? | `iw` 6.17 is in every radio image's manifest. The `iwinfo` command is NOT (only its library, for the web interface). So the prototype parses `iw`. | image manifests |
| Output format | `BSS <mac>(on <if>)`, `\tfreq: <MHz>[.<n>]`, `\tsignal: <d>.<dd> dBm`, `\tSSID: <escaped name>` | `iw-6.17/scan.c` lines 2651, 2692, 2714 |
| Can a network name forge a line? | No. `iw` prints names with every non-printable byte, including newline and tab, as `\xNN`, and the parser only accepts lines that start at column 0 with `BSS ` or with one tab and the key. Tested with hostile names. | `iw-6.17/util.c` `print_ssid_escaped` |
| Scanning on an interface that is serving clients | Needs the `ap-force` flag (sets `NL80211_SCAN_FLAG_AP`) and the driver feature `NL80211_FEATURE_AP_SCAN`; without both the kernel refuses. | `scan.c` 427; `net/mac80211/cfg.c` 3197 |
| Driver feature, Qualcomm 5 GHz (Luma, EA8300, CF-EW72) | mainline `ath10k` sets it. The images use the `ath10k-ct` fork, whose source is not in my tree: expected the same, **unverified**. | `ath10k/mac.c` 10229 |
| Driver feature, 2.4 GHz radios without hardware scan | set automatically by mac80211 | `net/mac80211/main.c` 897 |
| Driver feature, RT3200 (MediaTek `mt76`) | **unverified**: that driver's source is not in my tree | — |
| awk on the nodes | OpenWrt builds BusyBox awk with the maths library, but the BusyBox on the build machine has none, so the planner uses no `exp`/`log` at all | `.config` `FEATURE_AWK_LIBM=y` |

## What only hardware can answer
1. Does `iw dev <ap-if> scan ap-force` work on each of the four radio types, and how long is Wi-Fi interrupted? (Expect a few seconds
   off-channel per radio; on a radio that also carries the mesh, the mesh link pauses too.)
2. Does a scan from a mesh-carrying radio drop its mesh peers? If it does, those radios must report from their 2.4 GHz radio only
   and be heard by others instead of listening themselves.
3. Are the reported levels stable enough? One scan is one sample. If plans flip between runs, average several scans or require a
   minimum gain (for example 3 dB of total cost) before proposing a change.
4. Runtime of the planner on the R4S with the real number of radios.

## What I would build next, in this order
1. `chanreport.sh` on a node: its own radios (address, channel, free or fixed, from `uci` and `chanplan5`) plus `chanscan.sh` per radio.
2. Hub: collect reports from every node (same reach rules as `hubpush.sh`), translate addresses to radios, run the planner per band.
3. Monitor tab: "Propose channels" shows the plan and the before/after cost; "Apply" sends it through `hubpush.sh`, all or nothing.
4. Only after weeks of sensible proposals: a schedule.

"Hub outward" is taken to mean: the hub collects, decides and pushes; nodes never choose for themselves. Say so if you meant an
order of assignment starting at the rack; with an exact search the order does not change the result.

## Limits that no planner removes
- Mesh-carrying radios (`rt3200mesh`, `lumamesh`, CF-EW72 5 GHz, EA8300 upper) stay on 149. On 5 GHz only the four cabled client-only
  radios can move, over three channels: with four radios in earshot of each other, two must share, and the planner picks the pair
  that hears each other least.
- Three non-overlapping channels per band. More would need the radar-shared channels, which were ruled out.
