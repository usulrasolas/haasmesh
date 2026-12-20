# Pull the latest haasmesh scripts onto this node and re-run setupnode.sh.
# HAASMESH_REPO overrides the source repository (default: this fork).
REPO=${HAASMESH_REPO:-usulrasolas/haasmesh}
. /root/script/pkg.sh
cd /root || exit 1

if pkg_installed git-http && [ -d haasmesh/.git ]; then
  cd haasmesh && git pull; cd - >/dev/null
else
  pkg_ensure unzip wget-ssl ca-bundle   # TLS is verified; no --no-check-certificate
  rm -f master.zip
  wget -q -O master.zip "https://github.com/$REPO/archive/refs/heads/master.zip" \
    || { echo "download failed"; exit 1; }
  unzip -q master.zip || { echo "bad zip"; rm -f master.zip; exit 1; }
  rm -rf haasmesh
  mv haasmesh-master haasmesh
  rm -f master.zip
fi

haasmesh/script/setupnode.sh
cd - >/dev/null
