#!/bin/sh
# usage: bg.sh <command> [args...]     start a long action in the background and show its output
#        bg.sh --show                  show the output of the last action again
# The web page gives up on a command after 60 seconds, and a command cut off half-way can leave nodes
# half-changed. So long actions (Wi-Fi changes, firmware updates) run detached from the page: this
# prints what the action has written so far, and "Show progress" in the monitor tab prints the rest.
# One action at a time.
D=${HAASMESH_BG_DIR:-/tmp/haasmesh-bg}
WAIT=${HAASMESH_BG_WAIT:-40}
mkdir -p "$D"
show() {
  cat "$D/log" 2>/dev/null
  if [ -d "$D/running" ]; then echo "== still running: press \"Show progress\" in a moment"; fi
}
if [ "$1" = "--show" ]; then [ -e "$D/log" ] || echo "no action has run yet"; show; exit 0; fi
[ $# -gt 0 ] || { echo "usage: bg.sh <command> [args...] | --show"; exit 1; }
mkdir "$D/running" 2>/dev/null || { echo "another action is still running:"; show; exit 1; }
: > "$D/log"
( "$@" >> "$D/log" 2>&1 < /dev/null; echo "== finished (exit $?)" >> "$D/log"; rmdir "$D/running" ) > /dev/null 2>&1 &
i=0; while [ -d "$D/running" ] && [ $i -lt "$WAIT" ]; do sleep 1; i=$((i+1)); done
show
