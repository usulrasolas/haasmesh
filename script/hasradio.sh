#!/bin/sh
# Exit 0 when this node has at least one Wi-Fi radio configured, 1 when it has none
# (the wired NanoPi R4S hub). Scripts that change Wi-Fi settings ask this first.
uci -q show wireless 2>/dev/null | grep -q "=wifi-device"
