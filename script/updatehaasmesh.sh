# Pull the latest haasmesh scripts onto this node and re-run setupnode.sh.
# HAASMESH_REPO overrides the source repository (default: this fork).
# NOTE: this runs the repository's master branch as root. It is not signed; whoever controls the
# repository controls your nodes. Keep the GitHub account protected (2FA) and the signing key offline.
REPO=${HAASMESH_REPO:-usulrasolas/haasmesh}
. /root/script/pkg.sh
cd /root || exit 1

if pkg_installed git-http && [ -d haasmesh/.git ]; then
  (cd haasmesh && git pull) || exit 1
else
  pkg_ensure unzip wget-ssl ca-bundle   # TLS is verified; no --no-check-certificate
  rm -rf hm.new; mkdir hm.new || exit 1
  wget -q -O hm.new/master.zip "https://github.com/$REPO/archive/refs/heads/master.zip" \
    || { echo "download failed"; rm -rf hm.new; exit 1; }
  (cd hm.new && unzip -q master.zip && rm -f master.zip) || { echo "bad zip"; rm -rf hm.new; exit 1; }
  new=$(ls -d hm.new/*/ 2>/dev/null | head -1); new=${new%/}
  # only replace the working copy once the new one is known to be complete
  [ -f "$new/script/setupnode.sh" ] || { echo "unexpected archive layout"; rm -rf hm.new; exit 1; }
  rm -rf haasmesh.old
  [ -d haasmesh ] && mv haasmesh haasmesh.old
  mv "$new" haasmesh || { echo "could not install the new copy, restoring the old one"; [ -d haasmesh.old ] && mv haasmesh.old haasmesh; rm -rf hm.new; exit 1; }
  rm -rf haasmesh.old hm.new
fi

ash haasmesh/script/setupnode.sh
cd - >/dev/null
