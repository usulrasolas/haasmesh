#!/bin/sh
# PROTOTYPE (not used by any button yet). Decide Wi-Fi channels for the whole mesh from what the radios hear.
#   chanplan.sh 2g|5g  < report
# Report lines (anything else is refused):
#   R <radio> <channel> free|fixed    one of our radios and the channel it is on now; "fixed" radios are never moved
#   H <radio> <radio> <dBm>           the first radio hears the second (one of ours) at this strength
#   F <radio> <channel> <dBm>         the radio hears somebody else's network on that channel
# Output:  SET <radio> <channel>  for each radio that should move,  NOCHANGE if none,  COST <now> <planned>.
#
# What is minimised: the summed power (in linear units, not dB) with which radios on overlapping channels hear
# each other, plus what they hear of foreign networks on overlapping channels. Powers add, dB do not.
# How: every assignment of the allowed channels to the free radios is considered. Costs are never negative, so
# a partial assignment that already costs as much as the best complete one cannot win and is skipped; that
# skips only assignments that cannot be better, so the result is the true minimum. Ties go to fewer changes.
band=$1
case "$band" in 2g|5g) ;; *) echo "usage: chanplan.sh 2g|5g < report" >&2; exit 1;; esac
awk -v band="$band" '
function die(m) { print "chanplan: line " NR ": " m > "/dev/stderr"; bad = 1; exit 1 }
# dBm to linear power without the maths library (some BusyBox builds have none): -100 dBm = 1 unit, +10 dB = x10
function pw(d,  k, p, r) { d += 100; if (d < 0) d = 0; p = 1; for (k = int(d / 10); k > 0; k--) p *= 10; r = d % 10
  return p * (r == 0 ? 1 : r == 1 ? 1.2589 : r == 2 ? 1.5849 : r == 3 ? 1.9953 : r == 4 ? 2.5119 : r == 5 ? 3.1623 : r == 6 ? 3.9811 : r == 7 ? 5.0119 : r == 8 ? 6.3096 : 7.9433) }
function blk(c) { return c == 36 || c == 40 ? 1 : c == 44 || c == 48 ? 2 : c == 149 || c == 153 ? 3 : c == 157 || c == 161 ? 4 : 100 + c }
function ov(a, b,  d) {                                              # how much two channels overlap, 0 to 1
  if (band == "5g") return blk(a) == blk(b) ? 1 : 0                  # 40 MHz blocks either coincide or do not
  d = a - b; if (d < 0) d = -d
  return d == 0 ? 1 : d == 1 ? 0.7272 : d == 2 ? 0.2714 : d == 3 ? 0.0375 : d == 4 ? 0.0054 : 0
}
function okchan(c) { return band == "5g" ? (c ~ /^(36|40|44|48|52|56|60|64|1[0-9][0-9])$/) : (c ~ /^([1-9]|1[0-4])$/) }
function oksig(s) { return s ~ /^-?[0-9]+$/ && s + 0 <= 0 && s + 0 >= -120 }
BEGIN { nch = split(band == "5g" ? "36 44 157" : "1 6 11", CH, " ") }
NF == 0 { next }
$1 == "R" { if (NF != 4 || $2 !~ /^[A-Za-z0-9._:-]+$/ || !okchan($3) || ($4 != "free" && $4 != "fixed") || ($2 in ix)) die("bad radio line")
            n++; id[n] = $2; ix[$2] = n; cur[n] = $3 + 0; fr[n] = ($4 == "free"); next }
$1 == "H" { if (NF != 4 || !oksig($4)) die("bad hears line"); hl[++nh] = $2 " " $3 " " $4; next }
$1 == "F" { if (NF != 4 || !okchan($3) || !oksig($4)) die("bad foreign line"); fl[++nfl] = $2 " " $3 " " $4; next }
{ die("unknown line") }
function nodecost(i, c,  j, s) {                                     # cost of radio i on channel c against radios already placed
  s = base[i, c]
  for (j = 1; j <= n; j++) if (placed[j] && ((i, j) in w)) s += w[i, j] * ov(c, ch[j])
  return s
}
function rec(k, sofar, moves,  i, c, x) {
  if (sofar > best + eps) return
  if (k > nfree) { if (sofar < best - eps || (sofar <= best + eps && moves < bestmoves)) { best = sofar; bestmoves = moves; for (i = 1; i <= n; i++) bch[i] = ch[i] } return }
  i = ord[k]
  for (x = 0; x < nch; x++) {                                         # try the channel it is on first: ties keep things as they are
    c = (x == 0 && iscand[cur[i]]) ? cur[i] : CH[x + (iscand[cur[i]] ? 0 : 1)]
    if (x > 0 && iscand[cur[i]]) { c = CH[x]; if (c == cur[i]) c = CH[nch] }
    ch[i] = c; placed[i] = 1
    rec(k + 1, sofar + nodecost(i, c), moves + (c != cur[i]))
    placed[i] = 0
  }
}
END {
  if (bad) exit 1
  if (n == 0) { print "chanplan: no radios in the report" > "/dev/stderr"; exit 1 }
  for (i = 1; i <= nch; i++) iscand[CH[i]] = 1
  for (k = 1; k <= nh; k++) { split(hl[k], f, " "); if (!(f[1] in ix) || !(f[2] in ix)) { print "chanplan: report about an undeclared radio: " hl[k] > "/dev/stderr"; exit 1 }
    a = ix[f[1]]; b = ix[f[2]]; if (a == b) continue; p = pw(f[3]); if (p > w[a, b]) { w[a, b] = p; w[b, a] = p } tot[a] += p; tot[b] += p }
  for (k = 1; k <= nfl; k++) { split(fl[k], f, " "); if (!(f[1] in ix)) { print "chanplan: report about an undeclared radio: " fl[k] > "/dev/stderr"; exit 1 }
    a = ix[f[1]]; p = pw(f[3]); tot[a] += p; for (i = 1; i <= nch; i++) base[a, CH[i]] += p * ov(CH[i], f[2]); fnow[a] += p * ov(cur[a], f[2]) }
  # cost of what is there now
  now = 0
  for (i = 1; i <= n; i++) { now += fnow[i]; for (j = i + 1; j <= n; j++) if ((i, j) in w) now += w[i, j] * ov(cur[i], cur[j]) }
  # fixed radios are in place from the start; free radios are tried heaviest first, which prunes most
  for (i = 1; i <= n; i++) if (!fr[i]) { placed[i] = 1; ch[i] = cur[i] } else free[++nfree] = i
  for (i = 1; i <= nfree; i++) { m = i; for (j = i + 1; j <= nfree; j++) if (tot[free[j]] > tot[free[m]]) m = j; t = free[i]; free[i] = free[m]; free[m] = t; ord[i] = free[i] }
  fixedcost = 0
  # what the fixed radios cost among themselves and against foreign networks is part of every plan
  for (i = 1; i <= n; i++) if (!fr[i]) { fixedcost += fnow[i]; for (j = i + 1; j <= n; j++) if (!fr[j] && ((i, j) in w)) fixedcost += w[i, j] * ov(cur[i], cur[j]) }
  # the present layout is a valid plan when every free radio is on an allowed channel: start from it as the one to beat
  best = 1e300; bestmoves = 1e9; eps = 1e-9 * (now + 1)
  rec(1, fixedcost, 0)
  for (i = 1; i <= n; i++) if (fr[i] && bch[i] != cur[i]) { print "SET", id[i], bch[i]; any = 1 }
  if (!any) print "NOCHANGE"
  printf "COST %.6f %.6f\n", now, best
}'
