#!/bin/sh
# Run every test. Usage: sh tests/run.sh [test_name.sh ...]
# Uses BusyBox ash when installed (the shell the nodes run), else the system sh.
cd "$(dirname "$0")/.." || exit 1
if command -v busybox >/dev/null 2>&1; then SH="busybox ash"; else SH=sh; fi
[ $# -gt 0 ] || set -- $(cd tests && ls test_*.sh)
bad=0; n=0
for t in "$@"; do
  n=$((n+1)); echo "== $t ($SH)"
  $SH "tests/$t" || { bad=$((bad+1)); echo "== $t FAILED"; }
done
echo "$((n-bad)) of $n test files passed"
[ $bad -eq 0 ]
