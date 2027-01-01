# Lockdown on a node (script/lockdown.sh): while locked, only the owner's keys open the node.
. "$(dirname "$0")/lib.sh"
L="$REPO/script/lockdown.sh"
OWN="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOwnerOwnerOwnerOwnerOwnerOwnerOwnerOwnerOwn owner@pc"
REC="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIRecoveryRecoveryRecoveryRecoveryRecoveryRec recovery"
HUB="ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQHubHubHubHub haasmesh hub"
BAD="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPlantedPlantedPlantedPlantedPlantedPlante intruder"
# a fake node: its own root, uptime file, process table, and recorders for the commands the script runs
node() {
  N=$(mktemp -d "$TMP/node.XXXXXX"); mkdir -p "$N/etc/haasmesh/keys" "$N/etc/dropbear" "$N/etc/init.d" "$N/run" "$N/proc" "$N/bin"
  printf '%s\n%s\n' "$OWN" "$REC" > "$N/etc/haasmesh/keys/owner"; printf '%s\n' "$HUB" > "$N/etc/haasmesh/keys/mgmt"
  printf '%s\n%s\n%s\n%s\n' "$OWN" "$REC" "$HUB" "$BAD" > "$N/etc/dropbear/authorized_keys"
  echo "1000.00 0" > "$N/uptime"
  for s in uhttpd dropbear; do printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n' "$s" "$N" > "$N/etc/init.d/$s"; chmod +x "$N/etc/init.d/$s"; done
  # uci stub: records every call; "changes" prints what the test staged
  printf '#!/bin/sh\necho "uci $*" >> "%s/calls"\n[ "$1" = changes ] && cat "%s/pending" 2>/dev/null\nexit 0\n' "$N" "$N" > "$N/bin/uci"; chmod +x "$N/bin/uci"
  printf '#!/bin/sh\necho "kill $*" >> "%s/calls"\n' "$N" > "$N/bin/fakekill"; chmod +x "$N/bin/fakekill"
  : > "$N/calls"
}
lk() { PATH="$N/bin:$PATH" HAASMESH_ROOT="$N" HAASMESH_UPTIME_FILE="$N/uptime" HAASMESH_LOCK_RUN="$N/run" HAASMESH_PROC="$N/proc" \
       HAASMESH_KILL="$N/bin/fakekill" HAASMESH_SELF=${SELF:-0} HAASMESH_NO_WATCH=1 sh "$L" "$@"; }
at() { echo "$1.00 0" > "$N/uptime"; }
AK() { cat "$N/etc/dropbear/authorized_keys"; }

node
out=$(lk status | head -n 1)
check  "an unlocked node reports OPEN" test "$out" = "OPEN"
check  "lock is accepted" lk lock 600 battle
check  "the owner key still opens the node" sh -c "grep -qxF '$OWN' '$N/etc/dropbear/authorized_keys'"
check  "the recovery key still opens the node" sh -c "grep -qxF '$REC' '$N/etc/dropbear/authorized_keys'"
refute "the hub's key is gone" grep -qF "haasmesh hub" "$N/etc/dropbear/authorized_keys"
refute "a key planted before the lock is gone" grep -qF "intruder" "$N/etc/dropbear/authorized_keys"
check  "nothing but the owner's keys is left (allowlist, not removal)" test "$(AK | wc -l)" -eq 2
check  "authorized_keys stays private (600)" test "$(stat -c %a "$N/etc/dropbear/authorized_keys")" = 600
check  "password login is switched off" grep -q "uci set dropbear.@dropbear\[0\].PasswordAuth=off" "$N/calls"
check  "root password login is switched off" grep -q "uci set dropbear.@dropbear\[0\].RootPasswordAuth=off" "$N/calls"
check  "the web server is stopped" grep -qx "uhttpd stop" "$N/calls"
check  "status says LOCKED with the time left and who" test "$(lk status | head -n 1)" = "LOCKED 600 battle"
check  "the lock is written to flash" test -s "$N/etc/haasmesh/lock/state"

# time: the monotonic clock only
at 1300
check  "time left counts down on uptime" test "$(lk status | head -n 1)" = "LOCKED 300 battle"
lk tick
refute "a tick before the deadline does not open the node" grep -qF "haasmesh hub" "$N/etc/dropbear/authorized_keys"
# a later, shorter lock must not shorten it (deadlines merge by maximum)
check  "a second, shorter lock is accepted" lk lock 60 drill
check  "but the deadline does not move earlier" test "$(lk status | head -n 1 | cut -d' ' -f2)" = 300
lk lock 900 battle >/dev/null
check  "deadline is the maximum of both" test "$(lk status | head -n 1 | cut -d' ' -f2)" = 900

# reboot: uptime restarts, the lock is re-applied for the whole period before anything else runs
printf '%s\n' "$BAD" >> "$N/etc/dropbear/authorized_keys"; rm -rf "$N/run"; mkdir "$N/run"; at 5; : > "$N/calls"
check  "boot re-applies a stored lock" lk boot
refute "a key added while the node was off is gone again" grep -qF "intruder" "$N/etc/dropbear/authorized_keys"
check  "boot counts the whole period again (never shorter)" test "$(lk status | head -n 1 | cut -d' ' -f2)" = 900
check  "boot keeps the web server down" grep -qx "uhttpd stop" "$N/calls"

# expiry: derived, not restored. The planted key never comes back.
at 2000; : > "$N/calls"; lk tick
check  "after the deadline a tick opens the node" test "$(lk status | head -n 1)" = "OPEN"
check  "the hub's key is back" grep -qxF "$HUB" "$N/etc/dropbear/authorized_keys"
check  "the owner's keys are still there" test "$(grep -c . "$N/etc/dropbear/authorized_keys")" -eq 3
refute "the planted key did not come back" grep -qF "intruder" "$N/etc/dropbear/authorized_keys"
check  "the web server is started again" grep -qx "uhttpd start" "$N/calls"
refute "password login is NOT switched back on on a node" grep -q "PasswordAuth=on" "$N/calls"
refute "the stored lock is gone" test -e "$N/etc/haasmesh/lock/state"
: > "$N/calls"; lk boot
check  "boot without a stored lock touches nothing" test ! -s "$N/calls"

# release by the owner, and the hub's password policy
node; lk lock 600 battle >/dev/null
check  "release opens the node at once" lk release
check  "release reports OPEN" test "$(lk status | head -n 1)" = "OPEN"
node; : > "$N/etc/haasmesh/keys/password-login"; lk lock 600 x >/dev/null; : > "$N/calls"; lk release >/dev/null
check  "a unit that normally allows passwords (the hub) gets them back" grep -q "PasswordAuth=on" "$N/calls"

# refusals: never lock a node nobody could log in to; never accept a malformed request
node; : > "$N/etc/haasmesh/keys/owner"
refute "a node without an owner key refuses to lock" lk lock 600 battle
check  "and stays as it was" grep -qF "haasmesh hub" "$N/etc/dropbear/authorized_keys"
node; printf 'command="sh" %s\nnot a key\n' "$OWN" > "$N/etc/haasmesh/keys/owner"
refute "owner lines with options or junk do not count as keys" lk lock 600 battle
node
for bad in "" 59 86401 abc "600;reboot" "-5" "6 0"; do refute "period '$bad' is refused" lk lock "$bad" battle; done
for bad in 'a b' 'x;y' '$(id)' "$(printf 'a\nb')" ABCDEFGHIJKLMNOPQRSTU; do refute "label '$bad' is refused" lk lock 600 "$bad"; done
check  "refused requests left the node open" test "$(lk status | head -n 1)" = "OPEN"
refute "an unknown command is refused" lk frobnicate

# what is pending or open when the lock lands
node; printf "wireless.mesh0.mesh_id='x'\n-network.lan.ipaddr\n" > "$N/pending"
mkdir -p "$N/proc/1" "$N/proc/50" "$N/proc/60" "$N/proc/70" "$N/proc/71"
echo "1 (procd) S 0 0" > "$N/proc/1/stat";  echo procd > "$N/proc/1/comm"
echo "50 (dropbear) S 1 0" > "$N/proc/50/stat"; echo dropbear > "$N/proc/50/comm"      # the listener
echo "60 (dropbear) S 50 0" > "$N/proc/60/stat"; echo dropbear > "$N/proc/60/comm"     # someone else's session
echo "70 (dropbear) S 50 0" > "$N/proc/70/stat"; echo dropbear > "$N/proc/70/comm"     # the owner's session
echo "71 (ash) S 70 0" > "$N/proc/71/stat"; echo ash > "$N/proc/71/comm"               # ... running this script
SELF=71 lk lock 600 battle >/dev/null
check  "settings staged before the lock are discarded" grep -qx "uci revert wireless" "$N/calls"
check  "(every staged file)" grep -qx "uci revert network" "$N/calls"
check  "another open session is ended" grep -qx "kill 60" "$N/calls"
refute "the session delivering the lock is kept" grep -qx "kill 70" "$N/calls"
refute "the listener is kept" grep -qx "kill 50" "$N/calls"

# the hub's key: taken away for good, or replaced, by the owner
node
check  "hubkey remove is accepted" lk hubkey remove
refute "the hub's key is gone from the node" grep -qF "haasmesh hub" "$N/etc/dropbear/authorized_keys"
refute "and the planted key with it (the list is rebuilt)" grep -qF "intruder" "$N/etc/dropbear/authorized_keys"
NEW="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINewHubNewHubNewHubNewHubNewHubNewHubNewHu new hub"
check  "hubkey set takes one public key on stdin" sh -c "printf '%s\n' '$NEW' | PATH='$N/bin:$PATH' HAASMESH_ROOT='$N' HAASMESH_UPTIME_FILE='$N/uptime' HAASMESH_LOCK_RUN='$N/run' HAASMESH_NO_WATCH=1 sh '$L' hubkey set"
check  "the new hub key is authorised" grep -qxF "$NEW" "$N/etc/dropbear/authorized_keys"
refute "two lines are refused" sh -c "printf 'ssh-ed25519 AAAA a\nssh-ed25519 BBBB b\n' | HAASMESH_ROOT='$N' HAASMESH_LOCK_RUN='$N/run' sh '$L' hubkey set"
refute "a private key is refused" sh -c "echo '-----BEGIN OPENSSH PRIVATE KEY-----' | HAASMESH_ROOT='$N' HAASMESH_LOCK_RUN='$N/run' sh '$L' hubkey set"
lk lock 600 battle >/dev/null
refute "while locked, a replaced hub key is still not authorised" grep -qF "new hub" "$N/etc/dropbear/authorized_keys"

# the read-only watch key (the assistant's): fixed commands only, also while locked
node; WK="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIWatchWatchWatchWatchWatchWatchWatchWatchWa watch@pc"
check  "watchkey set takes one public key on stdin" sh -c "printf '%s\n' '$WK' | PATH='$N/bin:$PATH' HAASMESH_ROOT='$N' HAASMESH_UPTIME_FILE='$N/uptime' HAASMESH_LOCK_RUN='$N/run' HAASMESH_NO_WATCH=1 sh '$L' watchkey set"
WL='no-port-forwarding,no-agent-forwarding,no-X11-forwarding,no-pty,command="/root/script/watch.sh" '"$WK"
check  "the watch key is authorised with a forced command and no forwarding" grep -qxF "$WL" "$N/etc/dropbear/authorized_keys"
lk lock 600 battle >/dev/null
check  "the watch key still works while locked, still forced" grep -qxF "$WL" "$N/etc/dropbear/authorized_keys"
check  "locked: owner keys and the watch key, nothing else" test "$(AK | wc -l)" -eq 3
refute "a watch line smuggling its own options is dropped" sh -c "printf 'command=\"sh\" %s\n' '$WK' > '$N/etc/haasmesh/keys/watch'; PATH='$N/bin:$PATH' HAASMESH_ROOT='$N' HAASMESH_UPTIME_FILE='$N/uptime' HAASMESH_LOCK_RUN='$N/run' HAASMESH_NO_WATCH=1 sh '$L' lock 600 x >/dev/null; grep -q 'command=\"sh\"' '$N/etc/dropbear/authorized_keys'"
lk watchkey remove >/dev/null
refute "watchkey remove takes it away" grep -qF "watch@pc" "$N/etc/dropbear/authorized_keys"

# script/watch.sh: what the watch key can run. Nothing that changes the node, nothing free-form.
W="$REPO/script/watch.sh"; B="$TMP/wbin"
for c in logread batctl netstat ps uci ip iw; do mkstub "$B" $c "echo \"$c \$*\""; done
mkstub "$B" logread 'echo "kernel: DROP wan in: SRC=203.0.113.9"; echo "dropbear[1]: Bad password attempt"; echo "daemon: hello"'
export HAASMESH_LOGREAD="$B/logread"
w() { SSH_ORIGINAL_COMMAND="$1" HAASMESH_ROOT="$N" sh "$W"; }
check  "watch: log prints the system log" sh -c "SSH_ORIGINAL_COMMAND='log 50' HAASMESH_ROOT='$N' sh '$W' | grep -q hello"
check  "watch: fwlog keeps firewall lines only" test "$(w 'fwlog 50' | grep -c .)" -eq 1
check  "watch: auth keeps login lines only" sh -c "SSH_ORIGINAL_COMMAND='auth' HAASMESH_ROOT='$N' sh '$W' | grep -q 'Bad password'"
check  "watch: mesh runs batctl" sh -c "SSH_ORIGINAL_COMMAND='mesh' HAASMESH_ROOT='$N' sh '$W' | grep -q '^batctl o'"
check  "watch: keys lists who may log in without printing key material" sh -c "SSH_ORIGINAL_COMMAND='keys' HAASMESH_ROOT='$N' sh '$W' | grep -q 'owner@pc'"
refute "watch: (no key body in that list)" sh -c "SSH_ORIGINAL_COMMAND='keys' HAASMESH_ROOT='$N' sh '$W' | grep -q AAAAC3"
for bad in "" "sh" "log 50; reboot" 'log $(reboot)' "log 99999" "log -f" "reboot" "uci set x.y=z" "status extra" "log 5 5" "$(printf 'log\nreboot')"; do
  refute "watch: '$bad' is refused" w "$bad"
done
refute "watch: nothing runs without a forced command (no interactive use)" sh -c "unset SSH_ORIGINAL_COMMAND; HAASMESH_ROOT='$N' sh '$W'"
refute "watch.sh holds no command that changes a node" grep -Eq '(^|[;&| ])(rm|reboot|uci (set|commit|add|delete)|sysupgrade|passwd|kill|firstboot) ' "$W"

# wiring
check  "the boot hook runs before the network (START below 19)" sh -c "s=\$(sed -n 's/^START=//p' '$REPO/etc/init.d/haaslock'); [ \"\$s\" -lt 19 ]"
check  "the boot hook calls lockdown.sh boot" grep -q "lockdown.sh boot" "$REPO/etc/init.d/haaslock"
check  "a firmware update keeps the owner's keys" grep -qx "/etc/haasmesh/keys/" "$REPO/keep.d/ssh"
check  "a firmware update keeps a stored lock" grep -qx "/etc/haasmesh/lock/" "$REPO/keep.d/ssh"
finish
