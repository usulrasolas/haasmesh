#!/bin/sh
# Exit 0 when this node has a Wi-Fi mesh interface (wireless.mesh0), 1 when it has none:
# the wired house nodes and the R4S. Scripts that change the mesh name or key ask this first.
uci -q get wireless.mesh0 >/dev/null
