# Presets: what a LOCAL image carries so nothing has to be typed on a node after flashing.
# A --publish image must carry none of it.
. "$(dirname "$0")/lib.sh"
mkstub "$TMP/bin" make 'exit 0'
export HAASMESH_VERSION=202612300000 HAASMESH_SKIP_LUCI_PIN=1
export HAASMESH_ALLOW_NO_ROOT_PW=1   # most cases here are about other presets; the requirement itself is tested in test_buildguards.sh
H="$TMP/home"; mkdir -p "$H"
PUB="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeFakeFakeFakeFakeFakeFakeFakeFakeFakeFake owner@laptop"
secrets() { { printf "MESH_KEY='test-mesh-key-1'\nAP_KEY='test-ap-key-12'\n"; printf '%s\n' "$@"; } > "$H/.haasmesh-secrets"; }
run() { t=$1; shift; (cd "$t" && HOME="$H" sh haasmesh/script/setupnodebuild.sh "$@" >"$t/out.log" 2>&1); }
mode() { stat -c %a "$1" 2>/dev/null; }

secrets "ROOT_PW='correct horse 42'" "SSH_PUBKEY='$PUB'" "AP_SSID='Duck Farm'" "TIMEZONE='America/Chicago'"
t=$(fake_tree)
check  "rt3200 local build with every preset succeeds" run "$t" rt3200
F="$t/files"
check  "root password is stored as a SHA-512 hash" grep -q '^\$6\$' "$F/etc/haasmesh/rootpw.hash"
check  "the hash file is private (600)" test "$(mode "$F/etc/haasmesh/rootpw.hash")" = 600
refute "the plain root password is nowhere in the image" grep -rqF "correct horse 42" "$F"
check  "owner SSH key is authorised" grep -qxF "$PUB" "$F/etc/dropbear/authorized_keys"
check  "mesh-management key was created outside the repo" test -s "$H/.haasmesh-meshkey"
check  "mesh-management private key is private (600)" test "$(mode "$H/.haasmesh-meshkey")" = 600
check  "mesh-management public key is authorised" grep -qxF "$(cat "$H/.haasmesh-meshkey.pub" 2>/dev/null)" "$F/etc/dropbear/authorized_keys"
check  "authorized_keys is private (600)" test "$(mode "$F/etc/dropbear/authorized_keys")" = 600
refute "a node that is not the hub gets no private key" test -e "$F/root/.ssh/id_rsa"
check  "Wi-Fi name preset is stored" sh -c "test \"\$(cat '$F/etc/haasmesh/ap_ssid')\" = 'Duck Farm'"
check  "time zone name is stored" grep -qx "America/Chicago" "$F/etc/haasmesh/timezone"
check  "time zone rule is stored" grep -qx "CST6CDT,M3.2.0,M11.1.0" "$F/etc/haasmesh/timezone"
check  "the first-boot preset script is in the image" test -f "$F/etc/uci-defaults/80-haasmesh-preset"

cp "$H/.haasmesh-meshkey.pub" "$TMP/pub1"
t=$(fake_tree)
check  "r4s local build succeeds" run "$t" r4s
F="$t/files"
check  "the mesh-management key is reused, not regenerated" cmp -s "$TMP/pub1" "$H/.haasmesh-meshkey.pub"
check  "the hub carries the mesh-management private key" cmp -s "$H/.haasmesh-meshkey" "$F/root/.ssh/id_rsa"
check  "the hub's private key is private (600)" test "$(mode "$F/root/.ssh/id_rsa")" = 600
check  "the hub carries the matching public key" cmp -s "$H/.haasmesh-meshkey.pub" "$F/root/.ssh/id_rsa.pub"
check  "the hub authorises the owner key too" grep -qxF "$PUB" "$F/etc/dropbear/authorized_keys"
check  "the hub gets the root password preset" grep -q '^\$6\$' "$F/etc/haasmesh/rootpw.hash"

check  "the r4s build says its image holds the mesh-management private key" grep -qi "private key" "$t/out.log"
refute "the r4s build does not call its image free of secrets" grep -qi "no Wi-Fi keys are inside. Publish" "$t/out.log"
# only the public half lost (key copied to a new build machine): rebuilt from the private half, which must not change
cp "$H/.haasmesh-meshkey" "$TMP/priv1"; rm "$H/.haasmesh-meshkey.pub"; t=$(fake_tree)
check  "a build with the public half missing succeeds" run "$t" r4s
check  "the private mesh-management key is never replaced" cmp -s "$TMP/priv1" "$H/.haasmesh-meshkey"
check  "the public half is rebuilt from it" sh -c "test \"\$(cut -d' ' -f1,2 '$H/.haasmesh-meshkey.pub')\" = \"\$(cut -d' ' -f1,2 '$TMP/pub1')\""

for d in rt3200 r4s; do
  t=$(fake_tree); F="$t/files"
  check  "$d --publish build succeeds" run "$t" --publish $d
  for f in etc/haasmesh/rootpw.hash etc/haasmesh/ap_ssid etc/haasmesh/timezone etc/dropbear/authorized_keys root/.ssh/id_rsa root/.ssh/id_rsa.pub; do
    refute "$d --publish image has no $f" test -e "$F/$f"
  done
  refute "$d --publish image holds no private key anywhere" grep -rqE "BEGIN [A-Z ]*PRIVATE KEY" "$F"
done

secrets
t=$(fake_tree); F="$t/files"
check  "local build without optional presets succeeds" run "$t" luma
refute "no password hash without ROOT_PW" test -e "$F/etc/haasmesh/rootpw.hash"
refute "no Wi-Fi name preset without AP_SSID" test -e "$F/etc/haasmesh/ap_ssid"
refute "no time zone preset without TIMEZONE" test -e "$F/etc/haasmesh/timezone"
check  "the mesh-management key is still authorised" grep -qxF "$(cat "$H/.haasmesh-meshkey.pub")" "$F/etc/dropbear/authorized_keys"

t=$(fake_tree)
secrets "ROOT_PW='short'";                         refute "a root password under 8 characters is refused" run "$t" rt3200
secrets "AP_SSID='123456789012345678901234567890123'"; refute "a Wi-Fi name over 32 characters is refused" run "$t" rt3200
secrets "TIMEZONE='Mars/Olympus'";                 refute "an unknown time zone is refused" run "$t" rt3200
printf "MESH_KEY='test-mesh-key-1'\nAP_KEY='test-ap-key-12'\nSSH_PUBKEY='ssh-ed25519 AAAA one\nssh-ed25519 BBBB two'\n" > "$H/.haasmesh-secrets"
refute "more than one line in SSH_PUBKEY is refused" run "$t" rt3200
secrets "SSH_PUBKEY='not a key'";                  refute "something that is not an SSH public key is refused" run "$t" rt3200
secrets "SSH_PUBKEY='-----BEGIN OPENSSH PRIVATE KEY-----'"; refute "a private key in SSH_PUBKEY is refused" run "$t" rt3200

# ---- first-boot preset script, against a fake /etc
S="$REPO/device/common/etc/uci-defaults/80-haasmesh-preset"
LOG="$TMP/uci.log"; export LOG ZONE
mkstub "$TMP/bin" uci 'echo "$*" >> "$LOG"; case "$*" in "-q get system.@system[0].zonename") [ -n "$ZONE" ] && echo "$ZONE";; esac; exit 0'
HASH='$6$abcdefgh$0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ./0123456789abcdefghijklmnopqrstuv'
prep() { P="$TMP/p.$1"; rm -rf "$P"; mkdir -p "$P"; printf '%s\n' "$2" "daemon:*:0:0:99999:7:::" > "$P/shadow"; : > "$LOG"; }
apply() { HAASMESH_PRESET_DIR="$P" HAASMESH_SHADOW="$P/shadow" sh "$S" >/dev/null 2>&1; }
prep a "root:::0:99999:7:::"; echo "$HASH" > "$P/rootpw.hash"
check  "preset script runs" apply
check  "a root account without a password gets the preset hash" grep -qxF "root:$HASH::0:99999:7:::" "$P/shadow"
check  "other accounts are untouched" grep -qxF "daemon:*:0:0:99999:7:::" "$P/shadow"
refute "the hash file is removed after use" test -e "$P/rootpw.hash"
prep b 'root:$1$old$oldhash:0:99999:7:::'; echo "$HASH" > "$P/rootpw.hash"; apply
check  "an existing root password is never replaced" grep -qxF 'root:$1$old$oldhash:0:99999:7:::' "$P/shadow"
prep c "root:::0:99999:7:::"; echo 'x|e touch /tmp/pwned|' > "$P/rootpw.hash"; apply
check  "a malformed hash file changes nothing" grep -qxF "root:::0:99999:7:::" "$P/shadow"
prep d "root:::0:99999:7:::"; printf 'America/Chicago\nCST6CDT,M3.2.0,M11.1.0\n' > "$P/timezone"; ZONE=; apply
check  "time zone name is applied" grep -qxF "set system.@system[0].zonename=America/Chicago" "$LOG"
check  "time zone rule is applied" grep -qxF "set system.@system[0].timezone=CST6CDT,M3.2.0,M11.1.0" "$LOG"
prep e "root:::0:99999:7:::"; printf 'America/Chicago\nCST6CDT,M3.2.0,M11.1.0\n' > "$P/timezone"; ZONE=Europe/Berlin; apply
refute "a time zone the owner already chose is kept" grep -q "set system" "$LOG"
prep f "root:::0:99999:7:::"; check "preset script with nothing to do exits 0" apply

# ---- Wi-Fi name a joining node uses
check  "apssid.sh prints the preset name" sh -c "mkdir -p '$TMP/q' && echo 'Duck Farm' > '$TMP/q/ap_ssid' && test \"\$(HAASMESH_PRESET_DIR='$TMP/q' sh '$REPO/script/apssid.sh')\" = 'Duck Farm'"
check  "apssid.sh falls back to HaasMeshWifi" sh -c "test \"\$(HAASMESH_PRESET_DIR='$TMP/none' sh '$REPO/script/apssid.sh')\" = HaasMeshWifi"
refute "lookforparent.sh no longer hard-codes the joined Wi-Fi name" grep -q "ssid='HaasMeshWifi'" "$REPO/script/lookforparent.sh"
check  "lookforparent.sh asks apssid.sh" grep -q "apssid.sh" "$REPO/script/lookforparent.sh"

# ---- ready-to-paste switch configuration (two files: ports first, management last)
C="$REPO/switch/edgeswitch-48.cli"; M="$REPO/switch/edgeswitch-48-management.cli"
check  "switch port file exists" test -s "$C"
check  "switch management file exists" test -s "$M"
inblock() { awk -v r="$1" '$0=="interface " r {p=1; next} p && $0=="exit" {exit} p' "$C" | grep -qx "$2"; }
for r in 0/1-0/2 0/3-0/16; do check "ports $r get the large frame size" inblock $r "mtu 9216"; done
for r in 0/1-0/2 0/3-0/16 0/17-0/48 0/49-0/52; do check "ports $r have ingress filtering on" inblock $r "vlan ingressfilter"; done
for r in 0/1-0/2 0/3-0/16 0/17-0/48; do check "ports $r have PoE off" inblock $r "poe opmode shutdown"; done
check  "the unused SFP ports accept no tagged frames" inblock 0/49-0/52 "vlan acceptframe admituntaggedonly"
check  "the spare backhaul ports are switched off (an open port is a way into the mesh)" inblock 0/14-0/16 "shutdown"
check  "PoE is switched on for exactly one port" test "$(grep -c '^poe opmode auto$' "$C")" = 1
refute "passive 24 V PoE is never configured" grep -qi "^poe opmode passive24v" "$C"
check  "paging is switched off before anything prints" sh -c "test \"\$(grep -v '^!' '$C' | head -n 1)\" = 'terminal length 0'"
refute "'enable' is typed by hand, not pasted (it may ask for a password)" grep -qx "enable" "$C"
refute "the port file does not touch management" grep -q "^network " "$C"
check  "VLAN membership is shown for checking" sh -c "grep -qx 'show vlan 10' '$C' && grep -qx 'show vlan 20' '$C'"
check  "PoE mode per port is shown for checking" grep -qx "show poe port all" "$C"
check  "the management address is shown before saving" sh -c "awk '/^show network\$/{s=1} /^write memory confirm\$/{exit !s}' '$M'"
refute "the runbook check uses a command the nodes do not have" grep -q "foreachnode.sh hostname" "$REPO/RUNBOOK.md"
check  "management moves to VLAN 10" grep -qx "network mgmt_vlan 10" "$M"
check  "the configuration is saved without a prompt" grep -qx "write memory confirm" "$M"
check  "the runbook points at the port file" grep -q "switch/edgeswitch-48.cli" "$REPO/RUNBOOK.md"
check  "the runbook points at the management file" grep -q "switch/edgeswitch-48-management.cli" "$REPO/RUNBOOK.md"
check  "the runbook requires the serial console for the switch" grep -qi "serial console only" "$REPO/RUNBOOK.md"
finish
