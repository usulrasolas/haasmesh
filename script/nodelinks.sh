# Extra columns of the node table (nodeshtml.sh): link quality and Wi-Fi clients of each node, as plain text lines
#   tq 192.168.2.4 231 of 255, via 192.168.2.2      route in use from this node (batman-adv's own table)
#   clients 192.168.2.4 3 on 2.4 GHz, 5 on 5 GHz    stations on its access points (what every node publishes for the map)
# Two local reads: no ssh, no ping, nothing new for the other nodes to do. A node without usable data gets no line.
# alfred data can be written by ANY device on the LAN, so a record counts only if all of it has the expected
# form, and only numbers and node addresses from the patterns below are ever printed.
BH=${HAASMESH_BATHOSTS:-/etc/bat-hosts}
{ cat "$BH" 2>/dev/null; echo "== tq"; batctl o 2>/dev/null; echo "== clients"; alfred -r 67 2>/dev/null; } | awk '
BEGIN {
  h = "[0-9A-Fa-f][0-9A-Fa-f]"; mac = h ":" h ":" h ":" h ":" h ":" h
  node = "192\\.168\\.2\\.([1-9]|1[0-9])"; name = "[A-Za-z]-" node
}
/^== (tq|clients)$/ { part = $2; next }
# bat-hosts: MAC -> node address
part == "" { if ($0 ~ "^" mac " " name "$") ip[tolower($1)] = substr($2, 3); next }
part == "tq" {
  if ($0 !~ "^ [*] +" name " +[0-9]+\\.[0-9]+s +\\( *[0-9]+\\) +(" name "|" mac ") +\\[ *[A-Za-z0-9._-]+\\]$") next
  gsub(/[()]/, " ")
  n = substr($2, 3); q = $4 + 0
  if ($3 + 0 > 30 || q > 255 || n in done) next        # not heard for 30 s: the old value says nothing
  done[n] = 1
  hop = ($5 ~ /-/) ? substr($5, 3) : "another node"
  print "tq " n " " q " of 255, " (hop == n ? "direct" : "via " hop)
  next
}
{ # { "<mac>", "<interface> = Channel: <n> (...) ... = <mac> -55 dBm <mac> -60 dBm\x0a<interface> = ..." },
  if ($0 !~ "^[{] \"" mac "\", \".*\"(, [0-9]+)? [}],?$") next
  m = tolower(substr($0, 4, 17)); if (!(m in ip) || m in had) next
  had[m] = 1
  p = substr($0, 25); sub(/"(, [0-9]+)? [}],?$/, "", p)
  k = split(p, line, /\\x0a/); lo = hi = -1; bad = 0
  for (i = 1; i <= k; i++) {
    if (line[i] !~ /^phy[0-9.]+-ap[0-9]+ = /) continue  # access points only, not the mesh link
    if (split(line[i], f, / = ?/) != 3) { bad = 1; break }
    if (f[2] ~ /^Channel: unknown/) continue            # switched off
    if (f[2] !~ /^Channel: [0-9][0-9]?[0-9]? \(/) { bad = 1; break }
    split(f[2], c, " "); t = split(f[3], s, " "); if (t % 3) { bad = 1; break }
    for (j = 1; j <= t; j += 3) if (s[j] !~ "^" mac "$" || s[j+1] !~ /^-[0-9]+$/ || s[j+2] != "dBm") bad = 1
    if (c[2] + 0 <= 14) lo = (lo < 0 ? 0 : lo) + t / 3; else hi = (hi < 0 ? 0 : hi) + t / 3
  }
  if (bad || (lo < 0 && hi < 0) || lo > 999 || hi > 999) next
  print "clients " ip[m] " " (lo < 0 ? "" : lo " on 2.4 GHz") (lo >= 0 && hi >= 0 ? ", " : "") (hi < 0 ? "" : hi " on 5 GHz")
}'
