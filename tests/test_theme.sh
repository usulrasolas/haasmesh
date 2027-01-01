# The synthwave look (theme/): offline, small, readable, switchable, and purely cosmetic
. "$(dirname "$0")/lib.sh"
T="$REPO/theme"; CSS="$T/synth.css"; M="$REPO/monitor_tab.htm"
if command -v busybox >/dev/null 2>&1; then ASH="busybox ash"; else ASH=sh; fi
for f in synth.css synth.js header.ut footer.ut sysauth.ut shell.sh; do check "theme/$f exists" test -s "$T/$f"; done
check  "script/theme.sh exists" test -s "$REPO/script/theme.sh"

# ---- offline, small, no new packages
refute "no theme file loads anything from elsewhere (URL, @import, web font)" grep -rniE "https?:|@import|@font-face|src=[\"']?//|url\([\"']?(//|[^\"'d])" "$T"
size=$(cat "$T"/* "$REPO/script/theme.sh" "$REPO/device/common/etc/uci-defaults/85-haasmesh-theme" 2>/dev/null | wc -c)
check  "all theme files together are under 32 KB, which leaves 8 of the 40 KB limit for menu icons (now $size bytes)" test "$size" -gt 0 -a "$size" -le 32768
check  "theme/ holds text files only" test "$(find "$T" -type f ! -name '*.css' ! -name '*.js' ! -name '*.ut' ! -name '*.sh' | wc -l)" -eq 0
refute "no managed diffconfig selects an extra LuCI theme" sh -c "cd '$REPO/etc/config' && cat diffconfig_common diffconfig_r4s diffconfig_rt3200 diffconfig_luma diffconfig_ea8300 diffconfig_ew72 | grep -q luci-theme"
refute "the theme installs no package" grep -rqE "pkg_|apk |opkg " "$T" "$REPO/script/theme.sh"
check  "the preview (screenshots) is left out of the scripts release" sh -c "cd '$REPO' && git check-attr export-ignore docs/theme-preview | grep -q ': set'"

# ---- the monitor page is still the hardened page
refute "no eval in the monitor page or the theme" grep -rqE "eval *\(|new Function" "$M" "$T"
check  "only postcmd() puts a response into the page as HTML" test "$(grep innerHTML "$M" | grep -vE '^ *//' | grep -vcE 'innerHTML="(working\.\.\.|Trying to flash LED on node "\+n\+"\.\.\.)"')" -eq 1
check  "the page has the 17 inline click handlers it always had, and no more" test "$(sed '/^<script>/,$d' "$M" | grep -oE ' on[a-z]+="' | wc -l)" -eq 17
check  "the upstream attribution is still there" grep -q 'by DrAndyHaas. <a href="https://github.com/drandyhaas/haasmesh">' "$M"

check  "the page's own script is byte for byte the one from before the theme" test "$(sed -n '/^<script>/,/^<\/script>/p' "$M" | sha256sum | cut -d' ' -f1)" = 7f42d61308250321154563756dd84db2b9abc9ad23b5b6171846a0c993c787ec
JS="$T/synth.js"
refute "the theme script writes no HTML, sends nothing and runs no timer" grep -qE "innerHTML|outerHTML|insertAdjacentHTML|document\.write|setAttribute|\.on[a-z]+ *=|XHR|XMLHttpRequest|fetch|sendBeacon|WebSocket|setInterval|setTimeout|requestAnimationFrame|sessionStorage|cookie|Math\.random" "$JS"
check  "the one thing it stores is the position of the effects switch" test "$(grep -oE "localStorage[^;]*" "$JS" | grep -vcE "^localStorage\.(getItem\(FX\)|setItem\(FX, [a-z]+\))")" -eq 0
check  "the README states the limit" grep -q "40 KB" "$REPO/README.md"
check  "only the theme's page header loads it" sh -c "grep -q 'synth.js' '$T/header.ut' && ! grep -q 'synth' '$M'"
check "the README states the link quality and client steps the script uses" sh -c "set -- \$(sed -n 's/.*\(tq\|clients\): \[\([0-9]*\), \([0-9]*\)\].*/\2 \3/p' '$JS'); test \$# -eq 4 && grep -qF \"| link quality | \$1 or more | \$2 or more |\" '$REPO/README.md' && grep -qF \"| Wi-Fi clients | under \$3 | under \$4 |\" '$REPO/README.md'"
for l in nodes internet; do
  lim=$(sed -n "s/.*$l: \[\([0-9]*\), \([0-9]*\)\].*/\1 \2/p" "$JS" 2>/dev/null | head -n 1)
  check "the README states the $l latency steps the script uses (${lim:-none})" sh -c "test -n '$lim' && grep -qF '| $l | under ${lim% *} ms | under ${lim#* } ms |' '$REPO/README.md'"
done

# ---- link quality and Wi-Fi clients, from data the mesh already has (script/nodelinks.sh)
NL="$TMP/nl"; mkdir -p "$NL"; export HAASMESH_BATHOSTS="$NL/bat-hosts" BATO="$NL/o" A67="$NL/a67" NLLOG="$NL/log"; : > "$NLLOG"
mkstub "$TMP/nlbin" batctl 'echo "batctl $*" >> "$NLLOG"; cat "$BATO"'
mkstub "$TMP/nlbin" alfred 'echo "alfred $*" >> "$NLLOG"; cat "$A67"'
i=1; : > "$HAASMESH_BATHOSTS"; while [ $i -le 12 ]; do printf 'AA:BB:CC:00:00:%02d a-192.168.2.%d\n' $i $i >> "$HAASMESH_BATHOSTS"; i=$((i+1)); done
echo 'AA:BB:CC:00:00:99 a-192.168.2.<b>' >> "$HAASMESH_BATHOSTS"
cat > "$BATO" <<'X'
[B.A.T.M.A.N. adv 2025.4, MainIF/MAC: eth1.20/aa:bb:cc:00:00:01 (bat0/aa:bb:cc:00:01:01 BATMAN_IV)]
   Originator        last-seen (#/255) Nexthop           [outgoingIF]
 *     a-192.168.2.2    0.480s   (251)     a-192.168.2.2 [   eth1.20]
       a-192.168.2.2    0.480s   ( 90)     a-192.168.2.3 [   eth1.20]
 *     a-192.168.2.3    1.020s   ( 97)     a-192.168.2.2 [     mesh0]
 *     a-192.168.2.4   95.000s   (255)     a-192.168.2.4 [   eth1.20]
 *     a-192.168.2.5    0.100s   (300)     a-192.168.2.5 [   eth1.20]
 *     a-192.168.2.6    0.100s   (9<b>)     a-192.168.2.6 [   eth1.20]
 *     a-192.168.2.7    0.100s (      100.0)     a-192.168.2.7 [   eth1.20]
 *     a-192.168.2.8    0.100s   (200) de:ad:be:ef:00:01 [   eth1.20]
 * de:ad:be:ef:00:02    0.100s   (200) de:ad:be:ef:00:02 [   eth1.20]
 *     a-192.168.2.<img src=x> 0.100s   (200)     a-192.168.2.9 [   eth1.20]
 *     a-192.168.2.77    0.100s   (200)     a-192.168.2.77 [   eth1.20]
 *     a-192.168.2.10    0.100s   (200)     a-192.168.2.10 [   eth1.20] <script>x</script>
X
S1='DE:AD:BE:EF:00:01 -55 dBm'; S2='DE:AD:BE:EF:00:02 -71 dBm'
{ echo "{ \"aa:bb:cc:00:00:02\", \"phy0-ap0 = Channel: 6 (2.437 GHz) HT Mode: HT20 = $S1 $S2\\x0aphy1-ap0 = Channel: 36 (5.180 GHz) HT Mode: HE40 = $S1\\x0aphy1-mesh0 = Channel: 149 (5.745 GHz) HT Mode: HE40 = $S1 $S2\\x0a\" },"
  echo "{ \"aa:bb:cc:00:00:03\", \"phy0-ap0 = Channel: 11 (2.462 GHz) HT Mode: HT20 = \\x0a\", 1 },"
  echo "{ \"aa:bb:cc:00:00:04\", \"\" },"
  echo "{ \"aa:bb:cc:00:00:05\", \"phy0-ap0 = Channel: 6 (2.437 GHz) = <img src=x onerror=alert(1)>\\x0a\" },"
  echo "{ \"aa:bb:cc:00:00:06\", \"phy0-ap0 = Channel: 9999999 (x) = $S1\\x0a\" },"
  echo "{ \"aa:bb:cc:00:00:07\", \"phy0-ap0 = Channel: unknown (unknown) = \\x0a\" },"
  echo "{ \"aa:bb:cc:00:00:08\", \"mesh0 = Channel: 149 (5.745 GHz) = $S1\\x0a\" },"
  echo "{ \"aa:bb:cc:00:00:09\", \"phy0-ap0 = Channel: 6 (2.437 GHz) = $S1 junk\\x0a\" },"
  echo "{ \"aa:bb:cc:00:00:10\", \"bro\\\"ken \\\\ record\\x0a\" },"
  echo "{ \"aa:bb:cc:00:00:99\", \"phy0-ap0 = Channel: 6 (2.437 GHz) = $S1\\x0a\" }, 192.168.2.11 \$(reboot)"
  echo "clients 192.168.2.12 <script>x</script>"; } > "$A67"
$ASH "$REPO/script/nodelinks.sh" > "$NL/out" 2>/dev/null
cat > "$NL/want" <<'X'
clients 192.168.2.2 2 on 2.4 GHz, 1 on 5 GHz
clients 192.168.2.3 0 on 2.4 GHz
tq 192.168.2.2 251 of 255, direct
tq 192.168.2.3 97 of 255, via 192.168.2.2
tq 192.168.2.8 200 of 255, via another node
X
sort "$NL/out" > "$NL/sorted"
check  "nodelinks.sh reports the route in use and the clients per band, and drops every stale, malformed or hostile record" cmp "$NL/want" "$NL/sorted"
[ -s "$NL/out" ] && cmp -s "$NL/want" "$NL/sorted" || diff "$NL/want" "$NL/sorted"
check  "with one local read of each source, no ssh and no ping" test "$(sort "$NLLOG" | tr '\n' ';')" = "alfred -r 67;batctl o;"
: > "$BATO"; : > "$A67"; check "no data at all gives no output and no error" test -z "$($ASH "$REPO/script/nodelinks.sh" 2>&1)"
rm -f "$HAASMESH_BATHOSTS"; check "the same without a bat-hosts file" test -z "$($ASH "$REPO/script/nodelinks.sh" 2>&1)"

# ---- node table: the ping time that was already measured is printed, and nothing else changes
NS="$TMP/ns"; mkdir -p "$NS/script" "$NS/www"
sed "s|/root/script|$NS/script|g; s|/www|$NS/www|g; s|/root/|$NS/|g" "$REPO/script/nodeshtml.sh" > "$NS/script/nodeshtml.sh"
echo 'echo 192.168.2.1' > "$NS/script/myip.sh"; printf 'echo 192.168.2.1\necho 192.168.2.2\necho 192.168.2.12\n' > "$NS/script/nodes.sh"
echo ':' > "$NS/script/allnodes.sh"   # ping by path below: BusyBox may prefer its own
echo ':' > "$NS/script/alfredinfo.sh"; printf '192.168.2.1\n192.168.2.2\n192.168.2.12\n192.168.2.3\n' > "$NS/www/allnodes.txt"
sed "s|^ping |$TMP/nbin/ping |" "$REPO/script/pingip.sh" > "$NS/script/pingip.sh"; printf '%s\n' 'echo "tq 192.168.2.2 251 of 255, direct"; echo "tq 192.168.2.3 90 of 255, direct"; echo "clients 192.168.2.2 2 on 2.4 GHz"; echo "clients 192.168.2.3 4 on 5 GHz"' > "$NS/script/nodelinks.sh"; chmod +x "$NS"/script/*
mkstub "$TMP/nbin" ps 'echo alfredinfo; echo alfredinfo'
mkstub "$TMP/nbin" ping 'echo x >> "$PINGLOG"; for a in "$@"; do h=$a; done
case $h in *.3) echo "PING $h"; exit 1;; *.12) t="4.5<b>x";; *.2) t=12.345;; *) t=0.080;; esac
echo "64 bytes from $h: seq=0 ttl=64 time=$t ms"; echo "64 bytes from $h: seq=1 ttl=64 time=99.000 ms"'
export PINGLOG="$TMP/pings"; : > "$PINGLOG"
$ASH "$NS/script/nodeshtml.sh" > "$TMP/table" 2>/dev/null
check  "nodeshtml.sh prints the time of the ping it already made" grep -q 'class=greendot data-ms="12.345" onclick="flashNode(2)"' "$TMP/table"
check  "with one ping command per node, as before" test "$(wc -l < "$PINGLOG")" -eq 4
check  "a time that is not a number is left out" grep -q 'class=greendot data-ms="" onclick="flashNode(12)"' "$TMP/table"
refute "and never reaches the page" grep -q '<b>' "$TMP/table"
check  "a node that does not answer gets no time" test "$(grep -c 'class=reddot onclick="removeNode(3)"' "$TMP/table")" -eq 2
cells() { tr -d '\n' < "$TMP/table" | sed 's/<tr>/\n/g' | grep "^<th>[^0-9]*\(http:..$1\"[^>]*>\)*$1<" | sed 's/.*<\/span><\/th>//'; }
check  "the two new columns are plain text" test "$(cells 192.168.2.2)" = "<th>251 of 255, direct</th><th>2 on 2.4 GHz</th></tr>"
check  "a node that reports nothing says 'no data'" test "$(cells 192.168.2.12)" = "<th>no data</th><th>no data</th></tr>"
check  "a node that does not answer shows no old client count" sh -c "tr -d '\n' < '$TMP/table' | grep -q '90 of 255, direct</th><th>no data</th></tr></table>'"
check  "the node that made the table has no link to itself" test "$(cells 192.168.2.1)" = "<th>this node</th><th>no data</th></tr>"
check  "apart from the times the lamps are what they always were" sh -c "sed 's/ data-ms=\"[0-9.]*\"//' '$TMP/table' | grep -c 'class=greendot onclick=\"flashNode([0-9]*)\"></span>' | grep -qx 6"

# ---- readability: WCAG contrast computed from the custom properties
hex() { sed -n "s/^[[:space:]]*--h-$1:[[:space:]]*\(#[0-9a-fA-F]\{6\}\);.*/\1/p" "$CSS" 2>/dev/null | head -n 1; }
contrast() { awk -v a="$1" -v b="$2" '
  function h(c) { return index("0123456789abcdef", tolower(c)) - 1 }
  function p24(x,  y,i) { y=1; for (i=0;i<60;i++) y=(4*y+x*x/(y*y*y*y))/5; return x*x*y }   # x^2.4; BusyBox awk may lack exp()
  function ch(s,p,  v) { v=(h(substr(s,p,1))*16+h(substr(s,p+1,1)))/255; return v<=0.03928 ? v/12.92 : p24((v+0.055)/1.055) }
  function lum(s) { return 0.2126*ch(s,2)+0.7152*ch(s,4)+0.0722*ch(s,6) }
  BEGIN { if (length(a)!=7 || length(b)!=7) { print 0; exit }; x=lum(a); y=lum(b); if (x<y) { t=x; x=y; y=t }; printf "%.2f\n", (x+0.05)/(y+0.05) }'; }
check  "the contrast formula is right (black on white is 21)" test "$(contrast '#000000' '#ffffff')" = 21.00
for p in ink:bg dim:bg ink:grid dim:grid ink:panel dim:panel cyan:bg cyan:panel cyan-dim:bg pink:bg yellow:term dim:term pink:panel yellow:panel ink:term read:term cyan:term up:term down:term up:panel down:panel bg:cyan bg:cyan-dim bg:up bg:up-dim bg:down bg:down-dim bg:yellow bg:orange bg:pink bg:violet violet:bg violet:panel violet:raised violet:term orange:bg orange:panel orange:raised orange:term cyan:raised yellow:raised pink:raised ink:raised up:raised ink:haze dim:haze pink:haze cyan-dim:haze violet:haze orange:haze down:broken down:bg up:bg yellow:bg; do
  c=$(contrast "$(hex "${p%%:*}")" "$(hex "${p#*:}")")
  check "text --h-${p%%:*} on --h-${p#*:}: contrast $c is at least 4.5" awk "BEGIN { exit !($c >= 4.5) }"
done
check  "an up lamp also says UP"     sh -c "grep -E '\.greendot::before' '$CSS' | grep -q 'UP\"'"
check  "a flash runs once and lasts at least a second (never more than 3 a second)" grep -qE 'animation: hm-flash [1-9][0-9.]*s [a-z-]+ 1;' "$CSS"
refute "animations only move or fade (transform, opacity)" sh -c "sed -n '/@keyframes/p' '$CSS' | sed 's/@keyframes [a-z-]*//; s/(--[a-z-]*)//g; s/transform:/T/g; s/opacity:/O/g' | grep -q ':'"
check  "a down lamp also says DOWN" sh -c "grep -E '\.reddot::before' '$CSS' | grep -q 'DOWN\"'"
check  "every animation sits behind prefers-reduced-motion: no-preference" awk '/prefers-reduced-motion: no-preference/ {ok=1} /animation|@keyframes/ && !ok {bad=1} END {exit bad || !ok}' "$CSS"

# ---- one switch, on by default: HAASMESH_THEME at build time
mkstub "$TMP/bin" make 'exit 0'
export HAASMESH_VERSION=202612300000 HAASMESH_ALLOW_NO_ROOT_PW=1 HAASMESH_SKIP_LUCI_PIN=1
H="$TMP/home"; mkdir -p "$H"; printf "MESH_KEY='test-mesh-key-1'\nAP_KEY='test-ap-key-12'\n" > "$H/.haasmesh-secrets"
build() { v=$1; t=$2; shift 2; (cd "$t" && { [ "$v" = unset ] || export HAASMESH_THEME="$v"; } && HOME="$H" sh haasmesh/script/setupnodebuild.sh "$@" > "$t/out.log" 2>&1); }
NT=usr/share/haasmesh/theme
unset HAASMESH_THEME
t=$(fake_tree); check "a build with the switch untouched succeeds" build unset "$t" rt3200
check  "and ships the theme" cmp "$CSS" "$t/files/$NT/synth.css"
check  "and the first-boot step that applies it" test -s "$t/files/etc/uci-defaults/85-haasmesh-theme"
check  "and is not marked off" test ! -e "$t/files/etc/haasmesh/theme"
refute "the build does not replace /etc/banner (that would lose the OpenWrt release line)" test -e "$t/files/etc/banner"
check  "--publish ships it too" sh -c "cd '$t' && HOME='$H' sh haasmesh/script/setupnodebuild.sh --publish rt3200 >/dev/null 2>&1 && test -s files/$NT/synth.css"
cp "$t/.config" "$TMP/config.on"
check  "HAASMESH_THEME=0 builds" build 0 "$t" --publish rt3200
refute "HAASMESH_THEME=0 ships no theme files" test -e "$t/files/$NT"
check  "HAASMESH_THEME=0 marks the image as plain" grep -qx off "$t/files/etc/haasmesh/theme"
check  "the switch changes no build option or package" cmp "$TMP/config.on" "$t/.config"
refute "any other value is refused" build maybe "$t" rt3200
S="$REPO/script/setupnode.sh"
check  "a script update brings the theme along (setupnode.sh)" sh -c "grep -q '/root/haasmesh/theme /usr/share/haasmesh/theme' '$S' && grep -q '/root/script/theme.sh' '$S'"

# ---- script/theme.sh on a stand-in node
N="$TMP/node"; export UCIDB="$TMP/uci.db"
mkstub "$TMP/bin" uci '[ "$1" = -q ] && shift
case "$1" in
  get) v=$(sed -n "s|^$2=||p" "$UCIDB"); [ -n "$v" ] && echo "$v";;
  set) k=${2%%=*}; grep -v "^$k=" "$UCIDB" > "$UCIDB.n"; echo "$2" >> "$UCIDB.n"; mv "$UCIDB.n" "$UCIDB";;
  delete) grep -v "^$2=" "$UCIDB" > "$UCIDB.n"; mv "$UCIDB.n" "$UCIDB";;
  commit) :;;
esac'
mknode() { rm -rf "$N"; mkdir -p "$N/etc/profile.d" "$N/etc/haasmesh" "$N/www/luci-static/bootstrap" "$N/usr/share/ucode/luci/template/themes/bootstrap" "$N/usr/share/haasmesh"; cp -r "$T" "$N/$NT"
  printf ' ART\n |__| W I R E L E S S   F R E E D O M\n ---\n OpenWrt 25.12.7, r1 Name\n ---\n' > "$N/etc/banner"; cp "$N/etc/banner" "$TMP/banner.stock"
  echo keep > "$N/etc/profile.d/other.sh"; echo stock > "$N/etc/profile"; echo x > "$N/www/luci-static/bootstrap/cascade.css"
  printf 'luci.themes.Bootstrap=/luci-static/bootstrap\nluci.main.mediaurlbase=/luci-static/bootstrap\n' > "$UCIDB"; }
th() { HAASMESH_ROOT="$N" $ASH "$REPO/script/theme.sh" "$@"; }
media() { uci get luci.main.mediaurlbase; }
L=www/luci-static/haasmesh; D=etc/profile.d/00-haasmesh.sh
mknode; check "theme.sh applies the theme" th
check  "LuCI now uses it" test "$(media)" = /luci-static/haasmesh
check  "its stylesheet is served" cmp "$CSS" "$N/$L/synth.css"
check  "and its script" cmp "$T/synth.js" "$N/$L/synth.js"
check  "LuCI's own stylesheet is reused, not copied" test "$(readlink "$N/$L/cascade.css")" = ../bootstrap/cascade.css
check  "its templates are in place" cmp "$T/header.ut" "$N/usr/share/ucode/luci/template/themes/haasmesh/header.ut"
check  "the shell drop-in is in place" cmp "$T/shell.sh" "$N/$D"
check  "the banner keeps the OpenWrt release line" grep -q "OpenWrt 25.12.7, r1 Name" "$N/etc/banner"
refute "the banner no longer carries the stock art" grep -q "F R E E D O M" "$N/etc/banner"
check  "nothing else in /etc is touched" sh -c "grep -qx keep '$N/etc/profile.d/other.sh' && grep -qx stock '$N/etc/profile'"
cp "$N/etc/banner" "$TMP/b1"; th >/dev/null 2>&1; check "applying it twice changes nothing" cmp "$TMP/b1" "$N/etc/banner"
uci set luci.main.mediaurlbase=/luci-static/bootstrap-light; th >/dev/null 2>&1
check  "a theme chosen by hand later is respected" test "$(media)" = /luci-static/bootstrap-light
uci set luci.main.mediaurlbase=/luci-static/haasmesh
check  "'theme.sh off' runs" th off
check  "off: LuCI is back on its stock theme" test "$(media)" = /luci-static/bootstrap
refute "off: the theme is not offered any more" uci get luci.themes.HaasMesh
refute "off: no web files, templates or shell drop-in left" sh -c "ls -d '$N/$L' '$N/$D' '$N/usr/share/ucode/luci/template/themes/haasmesh' 2>/dev/null | grep -q ."
check  "off: the stock banner is back" cmp "$TMP/banner.stock" "$N/etc/banner"
th >/dev/null 2>&1; refute "off is remembered by the next script update" test -e "$N/$L"
check  "'theme.sh on' brings it back" sh -c "HAASMESH_ROOT='$N' sh '$REPO/script/theme.sh' on && test -e '$N/$L/synth.css'"
rm -rf "${N:?}/$NT"; check "a plain image over a themed node (settings kept) cleans up" th
check  "and leaves LuCI on its stock theme" test "$(media)" = /luci-static/bootstrap
mknode; echo "my own banner" > "$N/etc/banner"; th >/dev/null 2>&1; check "a banner you wrote yourself is left alone" grep -qx "my own banner" "$N/etc/banner"

# ---- shell drop-in: nothing at all may change for a command sent over ssh
P="$T/shell.sh"
export PS1=untouched
$ASH -c ". '$P'" > "$TMP/o" 2>&1; check "a non-interactive shell prints zero bytes" sh -c "test -e '$P' && test ! -s '$TMP/o'"
TERM=xterm-256color $ASH -c "set > '$TMP/s1'; . '$P'; set > '$TMP/s2'; echo \"\$PS1\" > '$TMP/ps'" >/dev/null 2>&1
check  "a non-interactive shell keeps every variable, PS1 included" sh -c "cmp '$TMP/s1' '$TMP/s2' && grep -qx untouched '$TMP/ps'"
TERM=xterm-256color $ASH -i -c ". '$P'; echo \"\$PS1\" > '$TMP/ps'" > "$TMP/o" 2>/dev/null </dev/null
check  "an interactive shell without a terminal prints nothing and keeps PS1" sh -c "grep -qx untouched '$TMP/ps' && ! grep -vE '^(BusyBox v.*|Enter .help.*|)\$' '$TMP/o'"   # ash greets by itself
if command -v script >/dev/null 2>&1; then
  esc=$(printf '\033')
  tty() { rm -f "$TMP/ps" "$TMP/s1" "$TMP/s2"; env "$@" script -qec "$ASH -i -c 'set > $TMP/s1; . $P; set > $TMP/s2; printf \"%s\\n\" \"\$PS1\" > $TMP/ps'" /dev/null 2>/dev/null </dev/null | tr -d '\r' > "$TMP/o"; }
  tty TERM=xterm-256color
  check "with a terminal the banner is coloured (256 colours)" grep -q "${esc}\[38;5;" "$TMP/o"
  check "and shows the name HaasMesh" grep -q "HaasMesh" "$TMP/o"
  check "and the prompt is user@host, path, #" sh -c "sed 's/\\\\\[[^]]*\[[^]]*\\\\\]//g' '$TMP/ps' | grep -qF '\u@\h \w \\\$ '"
  refute "every escape in the prompt is wrapped in \\[ \\] (line editing counts right)" sh -c "sed 's/\\\\\[[^]]*\[[^]]*\\\\\]//g; s/\\\\\[\\\\e\][^]]*\\\\\]//g' '$TMP/ps' | grep -q '\\\\e'"
  check "only PS1 changes in the login shell" sh -c "grep -vE '^(PS1|_)=' '$TMP/s1' > '$TMP/s1b'; grep -vE '^(PS1|_)=' '$TMP/s2' > '$TMP/s2b'; test -s '$TMP/s1b' && cmp '$TMP/s1b' '$TMP/s2b'"
  sed "s/$esc\[[0-9;]*m//g" "$TMP/o" | sed "1,/^Enter 'help'/d" | sed 1d > "$TMP/plain"
  check "the banner is at most 16 lines with the release lines, 80 columns, ASCII" awk '{ if (length($0)>80 || $0 ~ /[^ -~]/) bad=1 } END { exit bad || NR<5 || NR+3>16 }' "$TMP/plain"
  tty TERM=xterm; check "a 16-colour terminal gets basic colours only" sh -c "grep -q '$esc\[' '$TMP/o' && ! grep -q '38;5' '$TMP/o' '$TMP/ps'"
  for e in "TERM=dumb" "-u TERM" "NO_COLOR=1 TERM=xterm-256color"; do
    tty $e; check "no colour with $e, in banner or prompt" sh -c "grep -q HaasMesh '$TMP/o' && test -s '$TMP/ps' && ! grep -q '$esc' '$TMP/o' && ! grep -qE 'e\[|e\]' '$TMP/ps'"
  done
else echo "SKIP - banner and prompt on a terminal (needs script from util-linux)"; fi

# ---- the preview says what it is and shows the current stylesheet
V="$REPO/docs/theme-preview"
check  "the preview is marked as sample data" grep -q "SAMPLE DATA - preview only" "$V/index.html"
refute "the real page is not" grep -rqE "SAMPLE DATA|simulated" "$M" "$T"
check  "the demo is marked as simulated" grep -q "DEMO - simulated data" "$V/demo.html"
refute "the demo loads nothing from elsewhere" grep -qiE "@import|@font-face|<link|src=" "$V/demo.html"
check  "the demo uses the current theme files" sh -c "! grep -vxFf '$V/demo.html' '$CSS' && ! grep -vxFf '$V/demo.html' '$T/synth.js'"
refute "the preview loads nothing from elsewhere" grep -qiE "@import|@font-face|<link|src=" "$V/index.html"
check  "the preview is built from the current files (node docs/theme-preview/make.js)" sh -c "test -s '$V/index.html' && ! grep -vxFf '$V/index.html' '$CSS' && ! grep -vxFf '$V/index.html' '$T/synth.js'"

# ---- the real page in a browser: same requests, same output, theme on and off
if ! command -v node >/dev/null 2>&1 || ! node -e "require('playwright')" 2>/dev/null; then
  echo "SKIP - browser checks (need node and playwright with Chromium)"; finish; exit 0
fi

node "$REPO/tests/theme_page_check.js" "$REPO" > "$TMP/out" 2>&1; rc=$?
sed 's/^/  /' "$TMP/out"
check "every control of the monitor page works the same with the theme on and off" test $rc -eq 0
finish
