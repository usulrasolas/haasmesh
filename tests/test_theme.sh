# The synthwave look (theme/): offline, small, readable, switchable, and purely cosmetic
. "$(dirname "$0")/lib.sh"
T="$REPO/theme"; CSS="$T/synth.css"; M="$REPO/monitor_tab.htm"
if command -v busybox >/dev/null 2>&1; then ASH="busybox ash"; else ASH=sh; fi
for f in synth.css header.ut footer.ut sysauth.ut shell.sh; do check "theme/$f exists" test -s "$T/$f"; done
check  "script/theme.sh exists" test -s "$REPO/script/theme.sh"

# ---- offline, small, no new packages
refute "no theme file loads anything from elsewhere (URL, @import, web font)" grep -rniE "https?:|@import|@font-face|src=|url\([\"']?(//|[^\"'d])" "$T"
size=$(cat "$T"/* "$REPO/script/theme.sh" "$REPO/device/common/etc/uci-defaults/85-haasmesh-theme" 2>/dev/null | wc -c)
check  "all theme files together are under 24 KB (now $size bytes)" test "$size" -gt 0 -a "$size" -lt 24576
check  "theme/ holds text files only" test "$(find "$T" -type f ! -name '*.css' ! -name '*.ut' ! -name '*.sh' | wc -l)" -eq 0
refute "no managed diffconfig selects an extra LuCI theme" sh -c "cd '$REPO/etc/config' && cat diffconfig_common diffconfig_r4s diffconfig_rt3200 diffconfig_luma diffconfig_ea8300 diffconfig_ew72 | grep -q luci-theme"
refute "the theme installs no package" grep -rqE "pkg_|apk |opkg " "$T" "$REPO/script/theme.sh"
check  "the preview (screenshots) is left out of the scripts release" sh -c "cd '$REPO' && git check-attr export-ignore docs/theme-preview | grep -q ': set'"

# ---- the monitor page is still the hardened page
refute "no eval in the monitor page or the theme" grep -rqE "eval *\(|new Function" "$M" "$T"
check  "only postcmd() puts a response into the page as HTML" test "$(grep innerHTML "$M" | grep -vE '^ *//' | grep -vcE 'innerHTML="(working\.\.\.|Trying to flash LED on node "\+n\+"\.\.\.)"')" -eq 1
check  "the page has the 17 inline click handlers it always had, and no more" test "$(sed '/^<script>/,$d' "$M" | grep -oE ' on[a-z]+="' | wc -l)" -eq 17
check  "the upstream attribution is still there" grep -q 'by DrAndyHaas. <a href="https://github.com/drandyhaas/haasmesh">' "$M"

# ---- readability: WCAG contrast computed from the custom properties
hex() { sed -n "s/^[[:space:]]*--hm-$1:[[:space:]]*\(#[0-9a-fA-F]\{6\}\);.*/\1/p" "$CSS" 2>/dev/null | head -n 1; }
contrast() { awk -v a="$1" -v b="$2" '
  function h(c) { return index("0123456789abcdef", tolower(c)) - 1 }
  function p24(x,  y,i) { y=1; for (i=0;i<60;i++) y=(4*y+x*x/(y*y*y*y))/5; return x*x*y }   # x^2.4; BusyBox awk may lack exp()
  function ch(s,p,  v) { v=(h(substr(s,p,1))*16+h(substr(s,p+1,1)))/255; return v<=0.03928 ? v/12.92 : p24((v+0.055)/1.055) }
  function lum(s) { return 0.2126*ch(s,2)+0.7152*ch(s,4)+0.0722*ch(s,6) }
  BEGIN { if (length(a)!=7 || length(b)!=7) { print 0; exit }; x=lum(a); y=lum(b); if (x<y) { t=x; x=y; y=t }; printf "%.2f\n", (x+0.05)/(y+0.05) }'; }
check  "the contrast formula is right (black on white is 21)" test "$(contrast '#000000' '#ffffff')" = 21.00
for p in ink:bg dim:bg ink:grid dim:grid ink:panel dim:panel cyan:bg cyan:panel cyan-dim:bg pink:bg pink:panel yellow:panel ink:term read:term cyan:term up:term down:term warn:term up:panel down:panel bg:cyan bg:cyan-dim bg:up bg:up-dim bg:down bg:down-dim bg:yellow; do
  c=$(contrast "$(hex "${p%%:*}")" "$(hex "${p#*:}")")
  check "text --hm-${p%%:*} on --hm-${p#*:}: contrast $c is at least 4.5" awk "BEGIN { exit !($c >= 4.5) }"
done
check  "an up lamp also says UP"     sh -c "grep -E '\.greendot::before' '$CSS' | grep -q 'UP\"'"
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
refute "the real page is not" grep -rq "SAMPLE DATA" "$M" "$T"
refute "the preview loads nothing from elsewhere" grep -qiE "@import|@font-face|<link|src=" "$V/index.html"
check  "the preview is built from the current files (node docs/theme-preview/make.js)" sh -c "test -s '$V/index.html' && ! grep -vxFf '$V/index.html' '$CSS'"

# ---- the real page in a browser: same requests, same output, theme on and off
if ! command -v node >/dev/null 2>&1 || ! node -e "require('playwright')" 2>/dev/null; then
  echo "SKIP - browser checks (need node and playwright with Chromium)"; finish; exit 0
fi

node "$REPO/tests/theme_page_check.js" "$REPO" > "$TMP/out" 2>&1; rc=$?
sed 's/^/  /' "$TMP/out"
check "every control of the monitor page works the same with the theme on and off" test $rc -eq 0
finish
