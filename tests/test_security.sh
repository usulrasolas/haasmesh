# Data from alfred, DHCP clients and the node list is written by ANY device on the LAN.
# It must never become a command, an ssh option, HTML or JavaScript.
. "$(dirname "$0")/lib.sh"
S2="$TMP/script"; cp -r "$REPO/script" "$S2"
WWW="$TMP/www"; mkdir -p "$WWW"; export HAASMESH_WWW="$WWW"
export HAASMESH_BATHOSTS="$TMP/bat-hosts" HAASMESH_LEASES="$TMP/dhcp.leases"
printf 'echo "$FAKE_IP"\n' > "$S2/myip.sh"; export FAKE_IP=192.168.2.1
mkstub "$TMP/bin" batctl 'exit 0'
# stub alfred: -r 64 = node addresses, -r 66 = interface MACs, -r 67 = Wi-Fi strengths; content from files
mkstub "$TMP/bin" alfred 'case "$*" in "-r 64") cat "$A64";; "-r 66") cat "$A66";; "-r 67") cat "$A67";; esac; exit 0'
mkstub "$TMP/bin" batadv-vis 'cat "$VIS"'
export A64="$TMP/a64" A66="$TMP/a66" A67="$TMP/a67" VIS="$TMP/vis"

# ---- node list
cat > "$A64" <<'X'
{ "aa:bb:cc:00:00:05", "192.168.2.5\x0a" },
{ "aa:bb:cc:00:00:01", "192.168.2.1\x0a" },
{ "aa:bb:cc:00:00:66", "192.168.2.66\x0a" },
{ "aa:bb:cc:00:00:99", "192.168.2.<img/src=x/onerror=alert(1)>\x0a" },
{ "aa:bb:cc:00:00:98", "-oProxyCommand=touch${IFS}/tmp/pwned\x0a" },
{ "aa:bb:cc:00:00:97", "192.168.2.5;reboot\x0a" },
{ "aa:bb:cc:00:00:96", "10.0.0.5\x0a" },
X
sh "$S2/nodes.sh" > "$TMP/nodes.out" 2>/dev/null
check  "nodes.sh lists the real nodes" sh -c "grep -qx 192.168.2.5 '$TMP/nodes.out' && grep -qx 192.168.2.1 '$TMP/nodes.out'"
check  "nodes.sh lists nothing but node addresses 192.168.2.1 to .19" sh -c "test \$(wc -l < '$TMP/nodes.out') -eq 2"
refute "no ssh option can come out of nodes.sh" grep -q -- "^-" "$TMP/nodes.out"
refute "no markup can come out of nodes.sh" grep -q "[<>;]" "$TMP/nodes.out"
printf '192.168.2.3\n192.168.2.<b>x\n192.168.2.300\nevil\n192.168.2.4 extra\n' > "$WWW/allnodes.txt"
sh "$S2/allnodes.sh" >/dev/null 2>&1
check  "allnodes.sh keeps valid stored entries" grep -qx 192.168.2.3 "$WWW/allnodes.txt"
check  "allnodes.sh adds the live nodes" grep -qx 192.168.2.5 "$WWW/allnodes.txt"
refute "allnodes.sh drops everything that is not a node address" grep -qvxE "192\.168\.2\.([1-9]|1[0-9])" "$WWW/allnodes.txt"

# ---- bat-hosts / ethers
cat > "$A66" <<'X'
{ "aa:bb:cc:00:00:05", "192.168.2.5 qqq br-lan Link encap:Ethernet HWaddr AA:BB:CC:00:00:05 qqq eth0 Link encap:Ethernet HWaddr AA:BB:CC:00:00:06 qqq\x0a" },
{ "aa:bb:cc:00:00:99", "192.168.2.9;id qqq br-lan Link encap:Ethernet HWaddr AA:BB:CC:00:00:99 qqq\x0a" },
{ "aa:bb:cc:00:00:98", "192.168.2.8 qqq br-lan Link encap:Ethernet HWaddr <script>x qqq\x0a" },
X
sh "$S2/bathosts.sh" >/dev/null 2>&1
check  "bathosts.sh names the real node's interfaces" grep -qx "AA:BB:CC:00:00:05 a-192.168.2.5" "$HAASMESH_BATHOSTS"
refute "bathosts.sh writes no line that is not '<mac> <letter>-<node address>'" grep -qvxE "([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2} [A-Za-z]-192\.168\.2\.([1-9]|1[0-9])" "$HAASMESH_BATHOSTS"

# ---- the map page, built by the real makebatmap.sh
cp "$REPO/dottop.html" "$REPO/dotbottom.html" "$WWW/"
map() { sh "$S2/makebatmap.sh" >/dev/null 2>&1; mkdir -p "$TMP/site/www"; rm -rf "$TMP/site/www/springy" "$TMP/site/node_modules"; cp -r "$REPO/springy" "$TMP/site/www/"; cp -r "$REPO/node_modules" "$TMP/site/"; cp "$WWW/dotbat.html" "$TMP/site/www/dotbat.html"; }
if command -v node >/dev/null 2>&1 && node -e "require('playwright')" 2>/dev/null; then
  # benign data: the page must still draw its graph when built by the real script
  cat > "$VIS" <<'X'
{ "source_version" : "2025.4", "algorithm" : 4, "vis" : [
{ "primary" : "aa:bb:cc:00:00:01", "neighbors" : [ { "router" : "aa:bb:cc:00:00:01", "neighbor" : "aa:bb:cc:00:00:02", "metric" : "1.016" } ], "clients" : [ "de:ad:be:ef:00:01" ] },
{ "primary" : "aa:bb:cc:00:00:02", "neighbors" : [ { "router" : "aa:bb:cc:00:00:02", "neighbor" : "aa:bb:cc:00:00:01", "metric" : "1.000" } ], "clients" : [ ] }
] }
X
  printf '%s\n' '{ "aa:bb:cc:00:00:01", "phy0-mesh0 = Channel: 149 (5.745 GHz) HT Mode: VHT40 = AA:BB:CC:00:00:02 -55 dBm\x0a" },' '{ "aa:bb:cc:00:00:02", "phy0-mesh0 = Channel: 149 (5.745 GHz) HT Mode: VHT40 = AA:BB:CC:00:00:01 -57 dBm\x0a" },' > "$A67"
  printf '%s\n' '{ "aa:bb:cc:00:00:01", "192.168.2.1 qqq br-lan Link encap:Ethernet HWaddr AA:BB:CC:00:00:01 qqq\x0a" },' '{ "aa:bb:cc:00:00:02", "192.168.2.2 qqq br-lan Link encap:Ethernet HWaddr AA:BB:CC:00:00:02 qqq\x0a" },' > "$A66"
  echo "1767000000 de:ad:be:ef:00:01 192.168.2.50 laptop 01:de:ad:be:ef:00:01" > "$HAASMESH_LEASES"
  map; node "$REPO/tests/map_page_check.js" "$TMP/site/www/dotbat.html" > "$TMP/out" 2>&1; rc=$?
  [ $rc -eq 0 ] || cat "$TMP/out"
  check "the map built by makebatmap.sh from ordinary data draws its graph" test $rc -eq 0
  # hostile data in every stream: none of it may run
  printf '%s\n' '{ "aa:bb:cc:00:00:01", "x'"'"';window.PWNED_A=1;//\x0a" },' > "$A67"
  printf '%s\n' '{ "vis" : [ { "primary" : "aa'"'"';window.PWNED_V=1;//", "neighbors" : [], "clients" : [ "</script><script>window.PWNED_S=1</script>" ] } ] }' > "$VIS"
  echo "1767000000 de:ad:be:ef:00:01 192.168.2.50 a';window.PWNED_L=1;// 01:de:ad:be:ef:00:01" > "$HAASMESH_LEASES"
  printf '%s\n' '{ "aa:bb:cc:00:00:01", "192.168.2.1 qqq br-lan Link encap:Ethernet HWaddr AA:BB:CC:00:00:01 qqq\x0a" },' > "$A66"
  map; node -e "
const {chromium}=require('playwright');(async()=>{const b=await chromium.launch();const p=await b.newPage();await p.goto('file://'+process.argv[1]);await p.waitForTimeout(400);
const r=await p.evaluate(()=>['PWNED_A','PWNED_V','PWNED_S','PWNED_L'].filter(k=>window[k]!==undefined));await b.close();console.log('ran:'+r.join(','));process.exit(r.length?1:0)})()" "$TMP/site/www/dotbat.html" > "$TMP/out" 2>&1; rc=$?
  [ $rc -eq 0 ] || cat "$TMP/out"
  check "hostile mesh, lease and vis data never runs as script on the map page" test $rc -eq 0
else
  echo "SKIP - map page checks (need node and playwright with Chromium)"
fi

if command -v node >/dev/null 2>&1 && node -e "require('playwright')" 2>/dev/null; then
  # one malformed Wi-Fi strength record must not blank the map
  cat > "$VIS" <<'X'
{ "source_version" : "2025.4", "algorithm" : 4, "vis" : [
{ "primary" : "aa:bb:cc:00:00:01", "neighbors" : [ { "router" : "aa:bb:cc:00:00:01", "neighbor" : "aa:bb:cc:00:00:02", "metric" : "1.016" } ], "clients" : [ ] },
{ "primary" : "aa:bb:cc:00:00:02", "neighbors" : [ { "router" : "aa:bb:cc:00:00:02", "neighbor" : "aa:bb:cc:00:00:01", "metric" : "1.000" } ], "clients" : [ ] }
] }
X
  printf '%s\n' '{ "aa:bb:cc:00:00:01", "bro"ken \\ record\x0a" },' > "$A67"; : > "$HAASMESH_LEASES"
  map; node "$REPO/tests/map_page_check.js" "$TMP/site/www/dotbat.html" > "$TMP/out" 2>&1; rc=$?
  [ $rc -eq 0 ] || cat "$TMP/out"
  check "a malformed Wi-Fi strength record does not blank the map" test $rc -eq 0
fi
check  "plain-text command output is shown as text, never as HTML" sh -c "test \$(grep -c 'postcmdtext(\"/root/script' '$REPO/monitor_tab.htm') -ge 12"
refute "only our own HTML builders may fill a page element as HTML" sh -c "grep -E '^[[:space:]]*postcmd\(' '$REPO/monitor_tab.htm' | grep -vqE 'nodeshtml.sh|internethtml.sh|makebatmap.sh|removenode.sh'"

# ---- the hub must not hand passwords to a machine that merely claims a node's address
check  "ssh refuses a host whose key changed, and learns new ones once" grep -qiE "^[[:space:]]*StrictHostKeyChecking[[:space:]]+accept-new" "$REPO/etc/ssh/ssh_config"
refute "ssh is not told to trust any host key" grep -qiE "^[[:space:]]*StrictHostKeyChecking[[:space:]]+no" "$REPO/etc/ssh/ssh_config"
refute "setpasswds.sh no longer forgets and re-learns host keys on every run" grep -qE "ssh-keygen -R|ssh-keyscan" "$REPO/script/setpasswds.sh"
check  "the hub's known host keys survive a firmware update" grep -qx "/root/.ssh/known_hosts" "$REPO/keep.d/ssh"
mkstub "$TMP/bin" ssh-keygen 'echo "ssh-keygen $*" >> "$KG"'; export KG="$TMP/kg.log"; : > "$KG"
printf '192.168.2.3\n192.168.2.13\n' > "$WWW/allnodes.txt"
sh "$S2/removenode.sh" 3 >/dev/null 2>&1
refute "removenode.sh removes the node" grep -qx 192.168.2.3 "$WWW/allnodes.txt"
check  "removenode.sh keeps other nodes (13 is not 3)" grep -qx 192.168.2.13 "$WWW/allnodes.txt"
check  "removenode.sh forgets that node's host key, so a re-flashed unit is accepted" grep -q "ssh-keygen -R 192.168.2.3" "$KG"
printf '192.168.2.3\n' > "$WWW/allnodes.txt"; : > "$KG"
refute "removenode.sh refuses anything but a node number" sh "$S2/removenode.sh" '3:/d;s/.*/x/;#'
check  "a refused removal changes nothing" grep -qx 192.168.2.3 "$WWW/allnodes.txt"
# ---- the page that runs commands as root must only answer a POST that carries the login session's token
L="$REPO/haas_mesh_tab.lua"
check  "webcmd requires POST and the session token (LuCI post())" grep -qE 'entry\(\{"admin", "haas_mesh_tab", "webcmd"\}, post\("webcmd"\)\)' "$L"
refute "webcmd is not reachable by a plain link (call())" grep -q 'call("webcmd")' "$L"
refute "the monitor tab never sends a command by GET" grep -qE "XHR\(\)\)\.get|XHR\.get|\.poll\(" "$REPO/monitor_tab.htm"
finish
