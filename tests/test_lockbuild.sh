# Lockdown in the image: the keys a LOCAL build puts on a node, and what it switches off.
. "$(dirname "$0")/lib.sh"
mkstub "$TMP/bin" make 'exit 0'
export HAASMESH_VERSION=202612310000 HAASMESH_SKIP_LUCI_PIN=1
H="$TMP/home"; mkdir -p "$H"
PUB="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeFakeFakeFakeFakeFakeFakeFakeFakeFakeFake owner@pc"
REC="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIRecRecRecRecRecRecRecRecRecRecRecRecRecRec recovery"
WAT="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIWatWatWatWatWatWatWatWatWatWatWatWatWatWat watch@pc"
secrets() { { printf "MESH_KEY='test-mesh-key-1'\nAP_KEY='test-ap-key-12'\nROOT_PW='correct horse 42'\n"; printf '%s\n' "$@"; } > "$H/.haasmesh-secrets"; }
run() { t=$1; shift; (cd "$t" && HOME="$H" sh haasmesh/script/setupnodebuild.sh "$@" >"$t/out.log" 2>&1); }

secrets "SSH_PUBKEY='$PUB'" "RECOVERY_PUBKEY='$REC'" "WATCH_PUBKEY='$WAT'"
t=$(fake_tree); check "node build with owner, recovery and watch keys succeeds" run "$t" rt3200; F="$t/files"
check  "owner key is in the node's owner list" grep -qxF "$PUB" "$F/etc/haasmesh/keys/owner"
check  "the recovery key is in the owner list too" grep -qxF "$REC" "$F/etc/haasmesh/keys/owner"
check  "the owner list holds nothing else" test "$(grep -c . "$F/etc/haasmesh/keys/owner")" -eq 2
check  "the hub's key is kept apart" cmp -s "$H/.haasmesh-meshkey.pub" "$F/etc/haasmesh/keys/mgmt"
check  "the watch key is kept apart" grep -qxF "$WAT" "$F/etc/haasmesh/keys/watch"
check  "the key lists are private (600)" test "$(stat -c %a "$F/etc/haasmesh/keys/owner")" = 600
check  "authorized_keys: owner, recovery, hub, watch" test "$(grep -c . "$F/etc/dropbear/authorized_keys")" -eq 4
check  "the watch key is forced to watch.sh from the first boot" grep -qxF "no-port-forwarding,no-agent-forwarding,no-X11-forwarding,no-pty,command=\"/root/script/watch.sh\" $WAT" "$F/etc/dropbear/authorized_keys"
check  "a node with an owner key takes no SSH passwords" test -e "$F/etc/haasmesh/keys-only"
refute "a node is not marked as a password-login unit" test -e "$F/etc/haasmesh/keys/password-login"
check  "the boot hook is in the image" test -x "$F/etc/init.d/haaslock"
check  "and enabled, ahead of the network" test -L "$F/etc/rc.d/S11haaslock"
check  "lockdown.sh is in the image" test -f "$F/root/script/lockdown.sh"
refute "a node no longer runs a root iperf3 server from boot" grep -q "^iperf3 -s" "$F/etc/rc.local"

t=$(fake_tree); check "hub build succeeds" run "$t" r4s; F="$t/files"
check  "the hub keeps password login in normal times" test -e "$F/etc/haasmesh/keys/password-login"
refute "the hub is not switched to keys only" test -e "$F/etc/haasmesh/keys-only"
check  "the hub can be locked too (owner list present)" grep -qxF "$PUB" "$F/etc/haasmesh/keys/owner"

t=$(fake_tree); check "HAASMESH_NODE_PASSWORD_SSH=1 keeps passwords on a node" env HAASMESH_NODE_PASSWORD_SSH=1 sh -c "cd '$t' && HOME='$H' sh haasmesh/script/setupnodebuild.sh rt3200 >out.log 2>&1"
refute "(no keys-only marker)" test -e "$t/files/etc/haasmesh/keys-only"

secrets
t=$(fake_tree); check "a build without an owner key still succeeds" run "$t" rt3200; F="$t/files"
refute "without an owner key, passwords stay on (nobody is locked out)" test -e "$F/etc/haasmesh/keys-only"
check  "and the build says lockdown is not available" grep -qi "lockdown" "$t/out.log"
secrets "RECOVERY_PUBKEY='$REC'"
t=$(fake_tree); refute "a recovery key without an owner key is refused" run "$t" rt3200
secrets "SSH_PUBKEY='$PUB'" "RECOVERY_PUBKEY='$PUB'"
t=$(fake_tree); refute "a recovery key equal to the owner key is refused" run "$t" rt3200
secrets "SSH_PUBKEY='$PUB'" "WATCH_PUBKEY='$PUB'"
t=$(fake_tree); refute "a watch key equal to the owner key is refused" run "$t" rt3200
secrets "SSH_PUBKEY='$PUB'" "RECOVERY_PUBKEY='-----BEGIN OPENSSH PRIVATE KEY-----'"
t=$(fake_tree); refute "a private key as recovery key is refused" run "$t" rt3200

secrets "SSH_PUBKEY='$PUB'" "RECOVERY_PUBKEY='$REC'"
t=$(fake_tree); check "release image builds" run "$t" --publish rt3200
refute "a release image carries nobody's keys" test -e "$t/files/etc/haasmesh/keys/owner"

# first boot: keys-only switches SSH passwords off, once
P="$TMP/preset"; mkdir -p "$P"; : > "$P/keys-only"; : > "$TMP/shadow"
mkstub "$TMP/ubin" uci "echo \"\$*\" >> '$TMP/uci.log'"
HAASMESH_PRESET_DIR="$P" HAASMESH_SHADOW="$TMP/shadow" sh "$REPO/device/common/etc/uci-defaults/80-haasmesh-preset"
check  "first boot switches SSH password login off" grep -q "set dropbear.@dropbear\[0\].PasswordAuth=off" "$TMP/uci.log"
check  "and root password login" grep -q "set dropbear.@dropbear\[0\].RootPasswordAuth=off" "$TMP/uci.log"
refute "the marker is used once" test -e "$P/keys-only"
check  "the speed test starts its own one-shot server" grep -q "iperf3 -s -1" "$REPO/script/speed.sh"
finish
