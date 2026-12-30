# Shared helpers. Source from a test:  . "$(dirname "$0")/lib.sh"
REPO=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
T_FAILS=0
ok() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; T_FAILS=$((T_FAILS+1)); }
check() { m=$1; shift; if "$@" >/dev/null 2>&1; then ok "$m"; else fail "$m"; fi; }    # command must succeed
refute() { m=$1; shift; if "$@" >/dev/null 2>&1; then fail "$m"; else ok "$m"; fi; }  # command must fail
finish() { [ "$T_FAILS" -eq 0 ] || { echo "$T_FAILS check(s) failed"; exit 1; }; }
# mkstub <dir> <name> <body>: executable stub, <dir> is put first in PATH
mkstub() {
  mkdir -p "$1"; printf '#!/bin/sh\n%s\n' "$3" > "$1/$2"; chmod +x "$1/$2"
  case ":$PATH:" in *":$1:"*) ;; *) PATH="$1:$PATH"; export PATH;; esac
}
# fake_tree: prints a temp OpenWrt-like directory holding a private copy of this repo as ./haasmesh
fake_tree() {
  t=$(mktemp -d "$TMP/tree.XXXXXX"); mkdir -p "$t/haasmesh" "$t/package/network/services/dnsmasq/files"
  for e in "$REPO"/* "$REPO"/.gitignore; do cp -r "$e" "$t/haasmesh/"; done   # no .git, no scratch dirs
  cp "$REPO/tests/fixtures/dhcp.conf" "$t/package/network/services/dnsmasq/files/dhcp.conf"
  echo "$t"
}

# dump <file>: one "section.option=value" line per option/list (anonymous sections are named by type)
dump() {
  awk '
    /^[ \t]*(#|$)/ { next }
    $1=="config" { sec=($3!="")?$3:$2; gsub(/\047/,"",sec); next }
    $1=="option" || $1=="list" { v=$0; sub(/^[ \t]*(option|list)[ \t]+[^ \t]+[ \t]+/,"",v); gsub(/^\047|\047$/,"",v); print sec "." $2 "=" v; next }
    { print "BAD LINE " NR ": " $0; bad=1 }
    END { exit bad }' "$1"
}
