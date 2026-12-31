# The synthwave look of the web interface, the login banner and the prompt: put it in place, or take it away.
# Usage: theme.sh [on|off]     (no argument: do what the switch says; on/off also sets the switch)
# The switch is /etc/haasmesh/theme: "off" = plain look, no file = on. HAASMESH_THEME=0 at build time ships "off".
# Runs on the first boot of every image (uci-defaults/85-haasmesh-theme) and after every script update (setupnode.sh).
R=$HAASMESH_ROOT                          # only for tests
SW=$R/etc/haasmesh/theme
SRC=/usr/share/haasmesh/theme             # an image holds the files here; after a script update it links to /root/haasmesh/theme
WWW=$R/www/luci-static/haasmesh
TPL=$R/usr/share/ucode/luci/template/themes/haasmesh
RC=$R/etc/profile.d/00-haasmesh.sh
OLD=$R/etc/haasmesh/banner.stock
case "$1" in
  "") ;;
  on) rm -f "$SW";;
  off) mkdir -p "$R/etc/haasmesh"; echo off > "$SW";;
  *) echo "usage: theme.sh [on|off]" >&2; exit 1;;
esac

if [ "$(cat "$SW" 2>/dev/null)" != off ] && [ -s "$R$SRC/synth.css" ]; then
  mkdir -p "$WWW" "$TPL" "$R/etc/profile.d" "$R/etc/haasmesh"
  # links, so nothing is stored twice: LuCI's own Bootstrap files stay the base, synth.css goes on top
  for f in cascade.css mobile.css logo.svg logo_48.png; do ln -sf "../bootstrap/$f" "$WWW/$f"; done
  ln -sf "$R$SRC/synth.css" "$WWW/synth.css"
  for f in header footer sysauth; do ln -sf "$R$SRC/$f.ut" "$TPL/$f.ut"; done
  ln -sf "$R$SRC/shell.sh" "$RC"
  # the drop-in draws our banner; of the stock one keep the release lines. A banner of your own is left alone.
  if grep -q 'F R E E D O M' "$R/etc/banner" 2>/dev/null; then
    cp "$R/etc/banner" "$OLD" && sed '1,/F R E E D O M/d' "$OLD" > "$R/etc/banner"
  fi
  # select it once; a theme picked by hand later (System, Language and Style) stays
  if [ -z "$(uci -q get luci.themes.HaasMesh)" ]; then
    uci set luci.themes.HaasMesh=/luci-static/haasmesh
    uci set luci.main.mediaurlbase=/luci-static/haasmesh
    uci commit luci
  fi
else
  rm -rf "$WWW" "$TPL"; rm -f "$RC"
  if [ -s "$OLD" ]; then cp "$OLD" "$R/etc/banner"; rm -f "$OLD"; fi
  if [ -n "$(uci -q get luci.themes.HaasMesh)" ]; then
    uci -q delete luci.themes.HaasMesh
    [ "$(uci -q get luci.main.mediaurlbase)" != /luci-static/haasmesh ] || uci set luci.main.mediaurlbase=/luci-static/bootstrap
    uci commit luci
  fi
fi
exit 0
