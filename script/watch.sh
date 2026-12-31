#!/bin/sh
# What the read-only "watch" key may run on a node. That key is tied to this script in authorized_keys
# (script/lockdown.sh), so whoever holds it gets these fixed reports and nothing else: no shell, no
# forwarding, nothing that changes the node. Everything printed is DATA from a possibly hostile network.
#   status | log [n] | fwlog [n] | auth [n] | mesh | clients | conns | listen | procs | keys | changes | files
R=$HAASMESH_ROOT   # tests only
LOGREAD=${HAASMESH_LOGREAD:-logread}
set -f
[ -n "$SSH_ORIGINAL_COMMAND" ] || { echo "watch: reports only (status, log, fwlog, auth, mesh, clients, conns, listen, procs, keys, changes, files)" >&2; exit 1; }
case "$SSH_ORIGINAL_COMMAND" in *[!a-z0-9\ ]*) echo "watch: refused" >&2; exit 1;; esac
set -- $SSH_ORIGINAL_COMMAND
cmd=$1; n=${2:-200}
[ $# -le 2 ] || { echo "watch: refused" >&2; exit 1; }
case "$cmd" in log|fwlog|auth) ;; *) [ $# -eq 1 ] || { echo "watch: refused" >&2; exit 1; };; esac
case "$n" in *[!0-9]*|"") echo "watch: refused" >&2; exit 1;; esac
[ "${#n}" -le 4 ] && [ "$n" -ge 1 ] && [ "$n" -le 2000 ] || { echo "watch: 1 to 2000 lines" >&2; exit 1; }
cap() { head -c 200000; }
case "$cmd" in
  status)  echo "host $(cat /proc/sys/kernel/hostname 2>/dev/null)"; echo "uptime-load $(cat /proc/uptime 2>/dev/null) / $(cat /proc/loadavg 2>/dev/null)"
           echo "version $(cat "$R/etc/haasmesh/version" 2>/dev/null)"; grep -E '^(MemTotal|MemAvailable)' /proc/meminfo 2>/dev/null
           sh "${0%/*}/lockdown.sh" status 2>&1;;
  log)     $LOGREAD 2>&1 | tail -n "$n" | cap;;
  fwlog)   $LOGREAD 2>&1 | grep -E 'DROP|REJECT|drop wan|reject wan|SRC=' | tail -n "$n" | cap;;
  auth)    $LOGREAD 2>&1 | grep -iE 'dropbear|authpriv|luci|uhttpd|password|login' | tail -n "$n" | cap;;
  mesh)    batctl o 2>&1 | cap; batctl n 2>&1 | cap;;
  clients) cat /tmp/dhcp.leases 2>/dev/null | cap; ip neigh 2>&1 | cap
           for i in $(iw dev 2>/dev/null | sed -n 's/^[ \t]*Interface //p'); do echo "== $i"; iw dev "$i" station dump 2>&1 | grep -E '^Station|signal:|connected time'; done | cap;;
  conns)   head -n 400 /proc/net/nf_conntrack 2>/dev/null | cap;;
  listen)  netstat -lntup 2>&1 | cap;;
  procs)   ps w 2>&1 | cap;;
  keys)    # who may log in: key type and comment only, with a short print of each line
           while read -r l; do [ -n "$l" ] || continue
             forced=no; case "$l" in *command=*) forced=yes;; esac
             echo "$(printf '%s' "$l" | sha256sum | cut -c1-16) forced=$forced $(printf '%s\n' "$l" | sed -E 's/.*(ssh-[a-z0-9]+|ecdsa-[a-z0-9-]+) [A-Za-z0-9+\/=]+ ?/\1 /')"
           done < "$R/etc/dropbear/authorized_keys" 2>/dev/null;;
  changes) uci changes 2>&1 | cap;;
  files)   for f in "$R"/root/script/*.sh "$R/etc/rc.local" "$R/etc/crontabs/root" "$R/etc/dropbear/authorized_keys" "$R/etc/passwd"; do [ -f "$f" ] && sha256sum "$f"; done 2>&1 | cap;;
  *)       echo "watch: refused" >&2; exit 1;;
esac
