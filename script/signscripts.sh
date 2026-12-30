#!/bin/sh
# Usage: signscripts.sh <usign-secret-key> [version]        (run in the haasmesh repository)
#
# Packs the COMMITTED scripts (git HEAD) and signs them with your firmware signing key, so that
# "Update these scripts" on a node only installs what you signed. Without this, whoever can push
# to the GitHub repository could run anything as root on every node.
# Output: scripts-release/ with four files. Upload them to the GitHub release tagged "scripts":
#   gh release create scripts --repo <owner>/haasmesh --notes "scripts" 2>/dev/null   # first time only
#   gh release upload scripts scripts-release/* --clobber --repo <owner>/haasmesh
# The version is a 12-digit UTC timestamp (default: now). Nodes refuse a version that is not newer
# than what they run, so an old signed release cannot be replayed.
die() { echo "signscripts: $*" >&2; exit 1; }
seckey=$1; ver=${2:-$(date -u +%Y%m%d%H%M)}
[ -n "$seckey" ] && [ -r "$seckey" ] || die "usage: $0 <usign-secret-key> [version]"
case "$ver" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) ;; *) die "version '$ver' is not a 12-digit timestamp (YYYYMMDDHHMM)";; esac
command -v usign >/dev/null 2>&1 || die "usign not found in PATH (after an OpenWrt build: staging_dir/host/bin/usign)"
top=$(git rev-parse --show-toplevel 2>/dev/null) || die "run inside the haasmesh git repository"
cd "$top" || exit 1
pub=${HAASMESH_PUBKEY:-etc/haasmesh/firmware.pub}
[ -s "$pub" ] && ! grep -q CHANGE_ME "$pub" || die "$pub is still the placeholder: commit your real public key first"
# sign exactly what is committed, so what you reviewed is what the nodes get
[ -z "$(git status --porcelain --untracked-files=no)" ] || die "there are uncommitted changes: commit or discard them first"
out=scripts-release; rm -rf "$out"; mkdir "$out" || exit 1
git archive --format=tar --prefix=haasmesh/ HEAD | gzip -n > "$out/haasmesh-scripts.tar.gz" || die "git archive failed"
echo "$ver" > "$out/scripts-version.txt"
(cd "$out" && sha256sum haasmesh-scripts.tar.gz scripts-version.txt > scripts.sha256sums) || exit 1
usign -S -m "$out/scripts.sha256sums" -s "$seckey" -x "$out/scripts.sha256sums.sig" || die "signing failed"
usign -V -q -m "$out/scripts.sha256sums" -p "$pub" -x "$out/scripts.sha256sums.sig" \
  || { rm -rf "$out"; die "this secret key does not match $pub: nodes would refuse the release"; }
echo "Signed scripts release $ver (commit $(git rev-parse --short HEAD)) in $out/"
