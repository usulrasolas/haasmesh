#!/bin/sh
# Lockdown: while a node is locked, ONLY the owner's keys open it (plus, read-only, the watch key). Everything else is closed: the hub's
# management key, any other key, password login, the web interface.
#
#   lockdown.sh lock <seconds 60..86400> [label]   lock, or extend a lock (a lock is never shortened)
#   lockdown.sh status                             "OPEN" or "LOCKED <seconds left> <label>"
#   lockdown.sh release                            open again now (only the owner can log in to say this)
#   lockdown.sh hubkey remove | hubkey set         take the hub's key away for good / install a new one (stdin)
#   lockdown.sh watchkey remove | watchkey set     the assistant's read-only key (script/watch.sh), same way
#   lockdown.sh boot | tick | watch                used by etc/init.d/haaslock and by this script
#
# How it is made safe (docs/superpowers/specs/2026-12-31-lockdown-independent-review.md):
# - Allowlist, not removal: authorized_keys is REBUILT from /etc/haasmesh/keys/owner. A key planted earlier is gone.
# - Derived, never saved and restored: opening rebuilds the list from keys/owner + keys/mgmt. A planted key stays gone.
# - Deadlines merge by maximum, counted on the uptime clock (the date comes through the gateway and cannot be trusted).
# - The lock is stored on flash; boot re-applies it for the WHOLE period before the network is up. It errs towards locked:
#   the owner's keys work throughout, so a lock that outlives its purpose costs the owner one "release".
# - A node with no owner key refuses to lock: nobody could log in to open it.
R=$HAASMESH_ROOT                                   # tests only
KEYS=$R/etc/haasmesh/keys                          # owner (owner + recovery key), mgmt (hub), password-login (hub only)
AK=$R/etc/dropbear/authorized_keys
ST=$R/etc/haasmesh/lock/state                      # "<period> <label>": present = locked
RUN=${HAASMESH_LOCK_RUN:-/tmp/haaslock}            # RAM: the deadline in uptime seconds
PROC=${HAASMESH_PROC:-/proc}
KILL=${HAASMESH_KILL:-kill}
MAXP=86400
die() { echo "lockdown: $*" >&2; exit 1; }
now() { u=$(cut -d. -f1 "${HAASMESH_UPTIME_FILE:-/proc/uptime}" 2>/dev/null); case "$u" in ""|*[!0-9]*) die "cannot read the uptime clock";; esac; echo "$u"; }

# one public key per line, nothing in front of the key type: an "option" such as command="..." never counts
ownerkeys() { grep -E '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-[a-z0-9-]+|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com) [A-Za-z0-9+/=]+( [ -~]*)?$' "$KEYS/owner" 2>/dev/null; }
hubkeys() { grep -E '(^| )(ssh-ed25519|ssh-rsa|ecdsa-sha2-[a-z0-9-]+) [A-Za-z0-9+/=]+( [ -~]*)?$' "$KEYS/mgmt" 2>/dev/null; }
# the assistant's read-only key: the options are written HERE, never taken from the stored line
WOPT='no-port-forwarding,no-agent-forwarding,no-X11-forwarding,no-pty,command="/root/script/watch.sh"'
watchkeys() { grep -E '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-[a-z0-9-]+) [A-Za-z0-9+/=]+( [ -~]*)?$' "$KEYS/watch" 2>/dev/null | sed "s|^|$WOPT |"; }
writekeys() { # stdin -> authorized_keys, private, replaced in one step
  mkdir -p "$R/etc/dropbear"; ( umask 077; cat > "$AK.new" ) && chmod 600 "$AK.new" && mv -f "$AK.new" "$AK" || die "could not write $AK"
}
locked() { [ -s "$ST" ]; }
left() { # seconds left; a lock whose deadline is not in RAM (fresh boot) is re-armed in full by "boot"
  u=$(cat "$RUN/until" 2>/dev/null); case "$u" in ""|*[!0-9]*) echo 0; return;; esac
  n=$(now); [ "$u" -gt "$n" ] && echo $((u - n)) || echo 0
}
passwords() { uci set "dropbear.@dropbear[0].PasswordAuth=$1"; uci set "dropbear.@dropbear[0].RootPasswordAuth=$1"; uci commit dropbear; }
svc() { [ -x "$R/etc/init.d/$1" ] && "$R/etc/init.d/$1" "$2"; }

apply() { # everything that makes "locked" true. Each step only closes something.
  { ownerkeys; watchkeys; } | writekeys
  for c in $(uci changes 2>/dev/null | sed -n 's/^-\{0,1\}\([A-Za-z0-9_]\{1,\}\)\..*/\1/p' | sort -u); do uci revert "$c"; done   # staged, uncommitted settings
  passwords off
  svc uhttpd stop
  svc dropbear reload
}
open() { # the normal state, rebuilt from its sources
  { ownerkeys; hubkeys; watchkeys; } | writekeys
  rm -f "$ST" "$RUN/until"
  [ -e "$KEYS/password-login" ] && passwords on
  svc uhttpd start
  svc dropbear reload
}
endsessions() { # end every ssh session except the one this command came in on
  mine=" "; p=${HAASMESH_SELF:-$$}
  while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null; do mine="$mine$p "; p=$(sed 's/.*) [A-Za-z] \([0-9]*\) .*/\1/' "$PROC/$p/stat" 2>/dev/null); done
  for d in "$PROC"/[0-9]*; do
    p=${d##*/}; [ "$(cat "$d/comm" 2>/dev/null)" = dropbear ] || continue
    pp=$(sed 's/.*) [A-Za-z] \([0-9]*\) .*/\1/' "$d/stat" 2>/dev/null)
    [ "$pp" = 1 ] && continue                       # the listener
    case "$mine" in *" $p "*) continue;; esac
    $KILL "$p"
  done
}
watch() { [ -n "$HAASMESH_NO_WATCH" ] || ( "$0" watch </dev/null >/dev/null 2>&1 & ); }

case "$1" in
  lock)
    case "$2" in ""|*[!0-9]*) die "usage: lockdown.sh lock <seconds 60..$MAXP> [label]";; esac
    [ "${#2}" -le 5 ] && [ "$2" -ge 60 ] && [ "$2" -le $MAXP ] || die "the period must be 60 to $MAXP seconds"
    by=${3:-owner}
    case "$by" in *[!a-z0-9-]*|"") die "the label may hold a-z, 0-9 and - only";; esac
    [ "${#by}" -le 16 ] || die "the label may be at most 16 characters"
    [ $# -le 3 ] || die "too many arguments"
    [ -n "$(ownerkeys)" ] || die "REFUSED: this node has no owner key (/etc/haasmesh/keys/owner). Locked, nobody could log in."
    period=$2; l=$(left); [ "$l" -gt "$period" ] && period=$l          # never shorter than what is already running
    mkdir -p "$RUN" "${ST%/*}"
    echo $(( $(now) + period )) > "$RUN/until"
    echo "$period $by" > "$ST" 2>/dev/null || echo "WARNING: could not store the lock on flash: it will not survive a reboot" >&2
    apply; endsessions; watch
    echo "LOCKED $period $by";;
  status)
    if locked; then read -r p by < "$ST"; [ -s "$RUN/until" ] && p=$(left); echo "LOCKED $p $by"; else echo "OPEN"; fi
    echo "owner keys: $(ownerkeys | grep -c .)   hub key: $(hubkeys | grep -c .)";;
  release)
    open; echo "OPEN";;
  boot)   # before the network: a stored lock applies again, for its whole period
    locked || exit 0
    read -r p by < "$ST"
    case "$p" in ""|*[!0-9]*) p=$MAXP;; esac; [ "$p" -le $MAXP ] || p=$MAXP
    [ -n "$(ownerkeys)" ] || { echo "lockdown: stored lock ignored, no owner key on this node" >&2; rm -f "$ST"; exit 0; }
    mkdir -p "$RUN"; echo $(( $(now) + p )) > "$RUN/until"
    apply; watch;;
  tick)   # open when the deadline has passed
    locked || exit 0
    [ -s "$RUN/until" ] || exit 0
    [ "$(left)" -gt 0 ] || open;;
  watch)
    while locked; do sleep 20; "$0" tick; done;;
  hubkey|watchkey)
    f=$KEYS/mgmt; [ "$1" = watchkey ] && f=$KEYS/watch
    case "$2" in
      remove) rm -f "$f";;
      set)
        k=$(cat); [ "$(printf '%s\n' "$k" | wc -l)" -eq 1 ] || die "one public key line on standard input, no more"
        printf '%s\n' "$k" | grep -qE '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-[a-z0-9-]+) [A-Za-z0-9+/=]+( [ -~]*)?$' || die "that is not one public key line"
        mkdir -p "$KEYS"; ( umask 077; printf '%s\n' "$k" > "$f" );;
      *) die "usage: lockdown.sh $1 remove | $1 set  (key on standard input)";;
    esac
    if locked; then { ownerkeys; watchkeys; } | writekeys; else { ownerkeys; hubkeys; watchkeys; } | writekeys; fi
    svc dropbear reload; echo "hub key: $(hubkeys | grep -c .)   watch key: $(watchkeys | grep -c .)";;
  *) die "usage: lockdown.sh lock <seconds> [label] | status | release | hubkey remove|set | watchkey remove|set";;
esac
