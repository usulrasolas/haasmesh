# Package-manager shim. Source it:  . /root/script/pkg.sh
# Uses apk (OpenWrt 25.12+) when present, otherwise opkg (older releases).
if command -v apk >/dev/null 2>&1; then PKGMGR=apk; else PKGMGR=opkg; fi

pkg_update() {
  if [ "$PKGMGR" = apk ]; then apk update; else opkg update; fi
}
pkg_installed() { # pkg_installed <name>
  if [ "$PKGMGR" = apk ]; then apk info -e "$1" >/dev/null 2>&1
  else opkg list-installed 2>/dev/null | grep -q "^$1 "; fi
}
pkg_install() { # pkg_install <name>...
  if [ "$PKGMGR" = apk ]; then apk add "$@"; else opkg install "$@"; fi
}
pkg_ensure() { # pkg_ensure <name>...  (update the index only if something is missing)
  missing=""
  for p in "$@"; do pkg_installed "$p" || missing="$missing $p"; done
  [ -z "$missing" ] && return 0
  pkg_update && pkg_install $missing
}
