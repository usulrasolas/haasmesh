# PROTOTYPE: channel planner (hub decides channels from what the nodes hear). Not wired to any button yet.
. "$(dirname "$0")/lib.sh"
S="$REPO/script"

# ---- reading a scan: the exact output format of iw 6.17 (scan.c), which is what the images carry
sh "$S/chanscan.sh" parse < "$REPO/tests/fixtures/iw_scan.txt" > "$TMP/scan" 2> "$TMP/err"
check  "a scan is reduced to: address, frequency, whole dBm" grep -qx "5c:a9:33:06:18:87 2412 -47" "$TMP/scan"
check  "5 GHz entries are read too" grep -qx "30:23:03:80:d3:02 5180 -71" "$TMP/scan"
check  "a fractional signal is rounded toward the weaker value" grep -qx "de:ad:be:ef:00:01 2437 -64" "$TMP/scan"
check  "a network NAME that looks like a signal line is not taken as one" sh -c "! grep -q -- ' -1$' '$TMP/scan'"
refute "text inside another field cannot invent a network" grep -q "aa:aa:aa:aa:aa:aa" "$TMP/scan"
check  "an escaped name cannot change the frequency of its entry" grep -qx "de:ad:be:ef:00:02 2462 -88" "$TMP/scan"
refute "an entry without a signal is left out" grep -q "de:ad:be:ef:00:03" "$TMP/scan"
check  "exactly the four complete entries come out" test "$(wc -l < "$TMP/scan")" -eq 4

# ---- the planner. Input lines:  R <radio> <channel> <free|fixed>   H <radio> <radio> <dBm>   F <radio> <channel> <dBm>
plan() { sh "$S/chanplan.sh" "$1" > "$TMP/out" 2> "$TMP/err"; }   # $1 = 2g or 5g, input on stdin
chan() { awk -v r="$1" '$1=="SET" && $2==r {print $3}' "$TMP/out"; }

printf 'R a 1 free\nR b 1 free\nH a b -50\n' | plan 2g
now() { c=$(chan "$1"); echo "${c:-$2}"; }   # channel after the plan: the new one, or the old one if it was not moved
check  "two radios that hear each other end up on different channels" test "$(now a 1)" != "$(now b 1)"
check  "only one of them has to move" test "$(grep -c '^SET ' "$TMP/out")" -eq 1

printf 'R a 6 free\nR m 6 fixed\nH a m -45\n' | plan 2g
refute "a fixed radio is never given a channel" grep -q "^SET m " "$TMP/out"
check  "the free radio moves away from the fixed one" test "$(chan a)" = 1 -o "$(chan a)" = 11

printf 'R a 6 free\nF a 6 -40\nF a 1 -80\n' | plan 2g
check  "a strong neighbour network is avoided, far enough to not overlap" test "$(chan a)" = 11
printf 'R a 1 free\nF a 3 -40\n' | plan 2g
check  "a neighbour on an in-between channel counts as overlapping" test "$(chan a)" = 11

# four radios in one room, three channels: the two that hear each other least must be the pair that shares
printf 'R a 1 free\nR b 1 free\nR c 1 free\nR d 1 free\nH a b -40\nH a c -42\nH a d -44\nH b c -46\nH b d -48\nH c d -75\n' | plan 2g
fin() { c=$(chan "$1"); echo "${c:-1}"; }
check  "with one channel too few, the weakest pair shares" test "$(fin c)" = "$(fin d)"
check  "and the others are all different" sh -c "[ $(fin a) != $(fin b) ] && [ $(fin a) != $(fin c) ] && [ $(fin b) != $(fin c) ]"

printf 'R a 1 free\nR b 6 free\nR c 11 free\nH a b -50\nH b c -50\nH a c -50\n' | plan 2g
refute "a plan that is already best changes nothing" grep -q "^SET " "$TMP/out"
check  "and says so" grep -q "^NOCHANGE" "$TMP/out"

printf 'R a 36 free\nR b 36 free\nR m 149 fixed\nR e 36 fixed\nH a b -50\nH a e -60\nH b e -90\nH a m -40\n' | plan 5g
check  "5 GHz: only 36, 44 and 157 are handed out (149 is the mesh)" sh -c "! grep '^SET ' '$TMP/out' | grep -qvE ' (36|44|157)$'"
check  "5 GHz: the radio that hears the fixed channel-36 radio leaves 36" test "$(fin5=$(chan a); echo ${fin5:-36})" != 36
printf 'R a 44 free\nF a 48 -40\n' | plan 5g
check  "5 GHz: channel 48 is the upper half of the 44 block and counts as the same" test -n "$(chan a)" -a "$(chan a)" != 44

# ---- bad input is refused, never guessed at
printf 'R a 1 free\nH a b -50\n' | plan 2g
refute "a report about a radio nobody declared is refused" test -s "$TMP/out"
printf 'R a 1 free\nR a;reboot 1 free\n' | plan 2g
refute "a radio name with shell characters is refused" test -s "$TMP/out"
printf 'R a 1 free\nF a 6 loud\n' | plan 2g
refute "a signal that is not a number is refused" test -s "$TMP/out"
printf 'R a 1 free\nR b 1 free\nH a b -50\n' | plan 6g
refute "an unknown band is refused" test -s "$TMP/out"

# ---- the answer is the best possible one: compare with trying every assignment
gen() { awk -v n="$1" -v seed="$2" 'BEGIN{srand(seed); split("1 6 11",C," ");
  for(i=1;i<=n;i++) printf "R r%d %d %s\n", i, C[int(rand()*3)+1], (rand()<0.2?"fixed":"free");
  for(i=1;i<=n;i++) for(j=i+1;j<=n;j++) if(rand()<0.7) printf "H r%d r%d %d\n", i, j, -40-int(rand()*50);
  for(i=1;i<=n;i++) if(rand()<0.6) printf "F r%d %d %d\n", i, int(rand()*11)+1, -40-int(rand()*50) }'; }
brute() { awk 'function ov(d){d=d<0?-d:d; return d==0?1:d==1?0.7272:d==2?0.2714:d==3?0.0375:d==4?0.0054:0}
  function pwr(d,  k, p, r) { d += 100; if (d < 0) d = 0; p = 1; for (k = int(d / 10); k > 0; k--) p *= 10; r = d % 10; return p * (r == 0 ? 1 : r == 1 ? 1.2589 : r == 2 ? 1.5849 : r == 3 ? 1.9953 : r == 4 ? 2.5119 : r == 5 ? 3.1623 : r == 6 ? 3.9811 : r == 7 ? 5.0119 : r == 8 ? 6.3096 : 7.9433) }
  $1=="R"{n++;id[n]=$2;ix[$2]=n;c[n]=$3;fr[n]=($4=="free")}
  $1=="H"{a=ix[$2];b=ix[$3];k=(a<b)?a SUBSEP b:b SUBSEP a; if(pwr($4)>w[k])w[k]=pwr($4)}
  $1=="F"{nf++;fa[nf]=ix[$2];fc[nf]=$3;fp[nf]=pwr($4)}
  function cost(  i,j,s){s=0;for(i=1;i<=n;i++){for(j=i+1;j<=n;j++)if((i SUBSEP j) in w)s+=w[i SUBSEP j]*ov(c[i]-c[j])}
    for(i=1;i<=nf;i++)s+=fp[i]*ov(c[fa[i]]-fc[i]); return s}
  function rec(i,  k){ if(i>n){x=cost(); if(best<0||x<best)best=x; return}
    if(!fr[i]){rec(i+1);return} for(k=1;k<=3;k++){c[i]=CH[k];rec(i+1)} }
  END{split("1 6 11",CH," ");best=-1;rec(1);printf "%.6f\n",best}'; }
bad=0
for seed in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  gen 7 $seed > "$TMP/inst"
  sh "$S/chanplan.sh" 2g < "$TMP/inst" > "$TMP/out" 2>/dev/null
  got=$(awk '$1=="COST"{print $3}' "$TMP/out"); want=$(brute < "$TMP/inst")
  awk -v g="$got" -v w="$want" 'BEGIN{d=g-w; if(d<0)d=-d; exit !(g!="" && d<=1e-6*(w+1))}' || { bad=$((bad+1)); echo "seed $seed: planner $got, best possible $want"; }
done
check  "on 20 random 7-radio layouts the plan costs exactly the minimum" test $bad -eq 0
gen 7 3 > "$TMP/inst"; sh "$S/chanplan.sh" 2g < "$TMP/inst" > "$TMP/out"
check  "the plan never costs more than what is there now" awk '$1=="COST"{exit !($3<=$2+1e-9)}' "$TMP/out"

# ---- it must be quick enough for the largest mesh (16 radio nodes) on a router
gen 16 42 > "$TMP/inst"; t0=$(date +%s); sh "$S/chanplan.sh" 2g < "$TMP/inst" > "$TMP/out" 2>&1; t1=$(date +%s)
echo "     (16 radios planned in $((t1-t0)) s on this machine)"
check  "16 radios are planned, and in under a minute here" sh -c "grep -q '^COST' '$TMP/out' && [ $((t1-t0)) -lt 60 ]"
finish
